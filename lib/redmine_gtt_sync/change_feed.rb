# frozen_string_literal: true

module RedmineGttSync
  # Delta feed for efficient resync (#7): the issues changed since a cursor,
  # so a client (QTask, an offline QField import) refreshes incrementally
  # instead of re-fetching a whole bundle.
  #
  # Correctness model, in client terms:
  # - The cursor is a (updated_on, id) position, not a bare timestamp. Paging
  #   uses a strict tuple comparison, so many rows sharing one second can
  #   neither be lost between pages nor loop forever on one page.
  # - Rows newer than the horizon are held back, and no cursor this feed hands
  #   out lies past it. The horizon is SETTLE_LAG_SECONDS ago, or earlier while
  #   an older transaction is still writing. A transaction that commits "in the
  #   past" (updated_on set before a slow commit) therefore still gets picked up
  #   by a later poll instead of being skipped forever.
  # - Delivery is at-least-once at the margins: a client must apply entries
  #   idempotently by issue id (last write wins locally).
  # - Deletions are NOT in the feed. Redmine hard-deletes issues, and an issue
  #   can also simply leave the user's visibility (moved to a private project),
  #   which no tombstone could represent. Reconciliation instead: request
  #   known_ids and drop local issues missing from it.
  # - The reverse happens too: an old issue can become visible without being
  #   changed (a new membership, a role change). It is in known_ids but never in
  #   the feed, so a client fetches the ids it does not hold.
  module ChangeFeed
    # Maximum entries per response; a client follows `more` and polls again.
    PAGE_LIMIT = 200

    # How long a row must have "settled" before the feed serves it. Redmine
    # sets updated_on in the application just before commit, so this only
    # needs to exceed the time between setting it and the first write.
    # Transactions that stay open longer are covered by oldest_open_write.
    SETTLE_LAG_SECONDS = 10

    # An open transaction holds the feed back for at most this long, so a stuck
    # session cannot stop it for every client. Changes committed by a
    # transaction older than this can be missed.
    OPEN_WRITE_LIMIT_SECONDS = 15 * 60

    # The largest id a bigint column holds.
    MAX_ID = (2**63) - 1

    # How far before a plain time the feed starts. Such a time comes from the
    # client's clock, or from the newest issue it holds. Neither knows about a
    # change that was being written when the client loaded its data, and the
    # clock may run ahead. Entries that repeat do no harm.
    PLAIN_TIME_OVERLAP_SECONDS = 60 * 60

    # A position in the feed. `id` breaks ties between rows updated in the
    # same instant (databases without sub-second datetime precision make such
    # ties common).
    # `plain` marks a bare time instead of a token from this feed.
    Cursor = Struct.new(:updated_on, :id, :plain)

    module_function

    # Parse a `since` value into a Cursor, or nil when malformed. Accepts the
    # token this feed returned (`<iso8601>/<id>`) or a plain ISO 8601 time for
    # a first sync (see PLAIN_TIME_OVERLAP_SECONDS).
    def parse_cursor(raw)
      value = raw.to_s.strip
      return nil if value.empty?

      time_part, id_part = value.split('/', 2)
      return nil unless id_part.nil? || id_part.match?(/\A\d+\z/)

      # In UTC, and two days inside the accepted years, so that no offset or
      # server time zone moves the value out of what PostgreSQL can compare.
      time = Time.iso8601(time_part).utc
      return nil unless RequestParams::YEARS.cover?(time.year)

      time = time.clamp(Time.utc(1, 1, 3), Time.utc(9999, 12, 29))

      # No issue has an id past the column's own range, and PostgreSQL raises
      # on a larger number instead of comparing it.
      id = id_part.to_i
      return nil if id > MAX_ID

      Cursor.new(time, id, id_part.nil?)
    rescue ArgumentError
      nil
    end

    def encode_cursor(cursor)
      "#{cursor.updated_on.utc.iso8601(6)}/#{cursor.id}"
    end

    # Build the feed payload. +scope+ must already be permission-scoped by the
    # controller (Issue.visible plus the use_gtt_sync project gate); +user+ is
    # the acting user the per-entry editable flag is resolved for. +limit+ is
    # parameterized for tests; the endpoint always serves PAGE_LIMIT.
    def build(scope, cursor, user:, include_known_ids: false, limit: PAGE_LIMIT)
      # Taken before the rows are read: a transaction that starts in between can
      # only write later timestamps.
      horizon = self.horizon
      cursor = with_overlap(cursor, horizon) if cursor.plain
      rows = page(scope, cursor, limit, horizon)
      more = rows.size > limit
      rows = rows.first(limit)
      preload(rows)

      last = rows.last
      payload = {
        'user' => RedmineGttSync.answered_user(user),
        'issues' => rows.map { |issue| entry(issue, user) },
        'next_since' => encode_cursor(next_cursor(cursor, last, horizon)),
        'more' => more
      }
      # All issue ids in scope, for deletion/visibility reconciliation (see
      # the module comment). Opt-in: plain integers, but potentially many.
      payload['known_ids'] = scope.order(:id).ids if include_known_ids
      payload
    end

    # The token a client starts from when it loads a bundle: everything changed
    # after this point comes through the feed. Take it BEFORE reading the
    # issues, so that a change made during the read is delivered again rather
    # than lost.
    def starting_token
      encode_cursor(Cursor.new(horizon, 0))
    end

    def with_overlap(cursor, horizon)
      Cursor.new([cursor.updated_on, horizon].min - PLAIN_TIME_OVERLAP_SECONDS, 0)
    end

    # The newest updated_on the feed may serve.
    def horizon
      settled = SETTLE_LAG_SECONDS.seconds.ago
      open_since = oldest_open_write
      return settled unless open_since

      [settled, open_since - SETTLE_LAG_SECONDS].min
    end

    # When the oldest transaction that has written something began, or nil. Its
    # rows are invisible until it commits, but already carry their updated_on. The
    # copy of a large project can stay open far longer than the settle lag.
    #
    # The database reports an age, not a time, because its clock need not agree
    # with the application's, which stamps updated_on.
    #
    # PostgreSQL shows a session the transaction times of its own database role,
    # which is the role every Redmine process uses. Other databases do not reach
    # this point in practice (redmine_gtt needs PostGIS) and keep the lag alone,
    # and so does a server that refuses the query: a feed without this
    # protection is better than none.
    def oldest_open_write
      connection = Issue.connection
      return nil unless connection.adapter_name.match?(/postg/i)

      now = Time.current # before the query, so that its duration errs to the safe side
      # The savepoint keeps a refused query from ending a transaction around us.
      age = connection.transaction(requires_new: true) { connection.select_value(<<~SQL.squish) }
        SELECT EXTRACT(EPOCH FROM clock_timestamp() - MIN(xact_start))
        FROM pg_stat_activity
        WHERE datname = current_database()
          AND usename = session_user
          AND pid <> pg_backend_pid()
          AND backend_xid IS NOT NULL
          AND xact_start > clock_timestamp() - interval '#{OPEN_WRITE_LIMIT_SECONDS} seconds'
      SQL
      age && (now - age.to_f)
    rescue ActiveRecord::StatementInvalid => e
      Rails.logger&.warn("[gtt_sync] cannot look for open transactions: #{e.message}")
      nil
    end

    # The last row served, or the position the client came with. A position past
    # the horizon moves back to it: handed back unchanged, it would skip every
    # change made until then.
    def next_cursor(cursor, last, horizon)
      return Cursor.new(last.updated_on, last.id) if last

      cursor.updated_on > horizon ? Cursor.new(horizon, 0) : cursor
    end

    # One page of settled rows after the cursor, in feed order, fetching one
    # extra row to learn whether more remain.
    def page(scope, cursor, limit, horizon)
      table = Issue.table_name
      scope
        .where(
          "#{table}.updated_on > :time OR (#{table}.updated_on = :time AND #{table}.id > :id)",
          time: cursor.updated_on, id: cursor.id
        )
        .where("#{table}.updated_on <= ?", horizon)
        .order(:updated_on, :id)
        .limit(limit + 1)
        .to_a
    end

    # The bundle summary plus the geometry itself, so a client can update its
    # local feature without a second request. No geometry key = the issue is
    # unplaced (matching the bundle's unplaced entries, which the summary
    # shape comes from).
    def entry(issue, user)
      summary = ProjectBundle.summary(issue, user)
      geojson = issue.geom && Geometry.to_geojson(issue.geom)
      geojson ? summary.merge('geometry' => geojson) : summary
    end

    def preload(rows)
      ActiveRecord::Associations::Preloader.new(
        records: rows, associations: ProjectBundle::SUMMARY_ASSOCIATIONS
      ).call
    end
  end
end
