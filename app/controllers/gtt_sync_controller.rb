# frozen_string_literal: true

# Endpoints for the QGIS/QField/OGC integration contract.
#
# Exposes a public capabilities probe and a single-issue JSON-LD document.
# Further contract endpoints (bulk geometry write, geometry-only PATCH, change
# feed, schema introspection, OGC API - Features / WFS-T) land in follow-ups.
class GttSyncController < ApplicationController
  # Capabilities is a public probe: a client should be able to discover what
  # the server offers before it has credentials. The issue document is real
  # data, so it stays behind login + visibility.
  skip_before_action :check_if_login_required, only: [:capabilities]
  accept_api_auth :capabilities, :issue, :issue_documents, :project_bundle,
                  :project_schema, :query_bundle, :changes,
                  :time_entries, :create_time_entry,
                  :publish_location, :user_locations

  # Query and path parameters that hold one value each. Checked before any
  # action reads them; see RedmineGttSync::RequestParams.
  SCALAR_PARAMS = %i[id ids since project_id query_id issue_id user_id from to
                     known_ids].freeze
  before_action :require_scalar_params
  before_action :require_accepted_credentials, except: [:capabilities]
  before_action :require_token_scopes, except: [:capabilities]

  # Hard cap on ids per batch request, so one call can't turn into an
  # unbounded response; a client with a larger scope chunks its requests.
  ISSUE_DOCUMENTS_LIMIT = 100

  # Cap on entries per time-entry index response; totals are computed over the
  # whole filtered scope, so a truncated list still carries a correct summary.
  TIME_ENTRIES_LIMIT = 200

  def capabilities
    render json: RedmineGttSync::Capabilities.report
  end

  # A single issue as a JSON-LD document. Issue.visible enforces the same
  # per-project/role visibility as the rest of Redmine; a hidden or missing id
  # is a 404 either way, so existence is not leaked.
  def issue
    issue = Issue.visible.find(params[:id])
    return unless integration_allowed?(issue.project)

    # Serve as JSON-LD so clients/intermediaries interpret the @context/@id.
    render json: RedmineGttSync::IssueDocument.build(
      issue, base_url: canonical_base_url, user: User.current
    ), content_type: 'application/ld+json'
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Issue not found' }, status: :not_found
  end

  # Batch form of #issue: ?ids=1,2,3 returns { "issues": [document, ...] } with
  # each entry in exactly the single-issue document shape. Exists for offline
  # packaging (qtask#65/#80/#82), where fetching one document per issue made
  # the serial loop the bottleneck on large scopes.
  #
  # Permission filtering matches the rest of the contract: Issue.visible gives
  # per-project view_issues scoping (visibility, private issues), the
  # use_gtt_sync project gate is pushed into the query like query_bundle, and
  # the per-user parts of each document (private notes, editable contract,
  # visible details) are handled inside IssueDocument.build. Ids that resolve
  # to nothing the user may see are omitted rather than reported, so existence
  # is not leaked - a client treats a missing entry like the single-issue 404.
  def issue_documents
    return unless integration_allowed_globally?

    # Malformed input is a client error (400), unlike a valid id that resolves
    # to nothing (omitted): silently dropping bad tokens would let a broken
    # client read `ids=1,abc` as a clean answer for issue 1. The cap counts raw
    # tokens (before dedup) so repeats can't smuggle an oversized request.
    raw_ids = params[:ids].to_s.split(',', -1)
    if raw_ids.empty?
      return render json: {
        error: 'ids is required: a comma-separated list of issue ids'
      }, status: :bad_request
    end
    if raw_ids.size > ISSUE_DOCUMENTS_LIMIT
      return render json: {
        error: "at most #{ISSUE_DOCUMENTS_LIMIT} ids per request"
      }, status: :bad_request
    end

    ids = raw_ids.map { |raw| RedmineGttSync::RequestParams.id(raw) }
    if ids.any?(&:nil?)
      return render json: {
        error: 'ids must be a comma-separated list of positive issue ids'
      }, status: :bad_request
    end

    issues = Issue.visible.where(id: ids.uniq, project_id: gtt_sync_project_ids).to_a
    preload_document_associations(issues)
    base = canonical_base_url
    user = User.current
    render json: {
      'issues' => issues.map do |issue|
        RedmineGttSync::IssueDocument.build(issue, base_url: base, user: user)
      end
    }
  end

  # Whole project in one optimized, permission-scoped payload. Project.visible
  # and Issue.visible enforce the same access control as the rest of Redmine.
  def project_bundle
    project = find_visible_project(params[:id])
    return unless integration_allowed?(project)

    # Eager-load the custom-value associations the bundle serializes
    # (visible_custom_field_values per issue), so a large project doesn't fan
    # out into an N+1 of per-issue custom-value/custom-field queries.
    #
    # Optional query_id narrows the project by a saved query's filters, run in
    # this project's context (mirrors Redmine's projects/:id/issues?query_id=N);
    # without it the whole project loads. Both query.issues and
    # project.issues.visible are view_issues-scoped, so visibility holds either
    # way. use_gtt_sync + view_issues for this single project were checked above.
    #
    # A project-scoped query can span the project's subtree (Redmine includes
    # subprojects when display_subprojects_issues is on, or when the query says
    # so), so the per-project use_gtt_sync gate is applied to the result - a
    # subproject that never enabled the integration must not ride in through
    # its parent's bundle.
    next_since = RedmineGttSync::ChangeFeed.starting_token
    if params[:query_id].present?
      query = IssueQuery.visible.find(params[:query_id])
      query.project = project
      issues = filter_issues_by_gtt_sync(query.issues)
    else
      issues = project.issues.visible.to_a
    end
    preload_issue_associations(issues)
    render json: RedmineGttSync::ProjectBundle.build(
      project, issues, base_url: canonical_base_url, user: User.current
    ).merge('next_since' => next_since)
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Project or query not found' }, status: :not_found
  end

  # Per-project editing schema (trackers/statuses/custom fields/writable fields)
  # for the current user.
  def project_schema
    project = find_visible_project(params[:id])
    return unless integration_allowed?(project)

    render json: RedmineGttSync::ProjectSchema.build(project, User.current)
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Project not found' }, status: :not_found
  end

  # All-projects bundle: issues split by geometry + unplaced, the boundaries of
  # every project represented, and a project directory. Optional query_id
  # applies a saved query's filters across every project the user may integrate
  # with (mirrors Redmine's issues?query_id=N); without it, all visible issues
  # load (the "All projects, no query" scope). Cross-project by nature, so it is
  # gated per project rather than on a single one.
  def query_bundle
    return unless integration_allowed_globally?

    next_since = RedmineGttSync::ChangeFeed.starting_token
    readable = nil
    issues =
      if params[:query_id].present?
        # A saved query runs across all projects it spans; gate the resulting
        # (already-materialized) array by use_gtt_sync in Ruby.
        query = IssueQuery.visible.find(params[:query_id])
        filter_issues_by_gtt_sync(query.issues)
      else
        # All projects, no query: push the use_gtt_sync gate into the DB - only
        # issues from projects the user may integrate with - rather than loading
        # every visible issue instance-wide and filtering in Ruby.
        readable = readable_projects
        Issue.visible.where(project_id: gtt_sync_project_ids).to_a
      end
    preload_issue_associations(issues)
    render json: RedmineGttSync::QueryBundle.build(
      issues, base_url: canonical_base_url, user: User.current,
              readable: readable, creatable_ids: creatable_project_ids
    ).merge('next_since' => next_since)
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Query not found' }, status: :not_found
  end

  # Delta feed: the issues changed since a cursor (see ChangeFeed for the
  # correctness model - cursor semantics, settle lag, deletion reconciliation).
  # Scope defaults to every project where the user may integrate; an optional
  # project_id narrows to one project, with the same 403 gate as the bundles.
  def changes
    cursor = RedmineGttSync::ChangeFeed.parse_cursor(params[:since])
    if cursor.nil?
      return render json: {
        error: 'since is required: a token from a previous response, ' \
               'or an ISO 8601 time for a first sync'
      }, status: :bad_request
    end

    scope =
      if params[:project_id].present?
        project = find_visible_project(params[:project_id])
        return unless integration_allowed?(project)

        Issue.visible.where(project: project)
      else
        return unless integration_allowed_globally?

        Issue.visible.where(project_id: gtt_sync_project_ids)
      end

    render json: RedmineGttSync::ChangeFeed.build(
      scope, cursor,
      user: User.current,
      # Strict opt-in: only the documented truthy forms enable the (large)
      # reconciliation id list; known_ids=0 stays off.
      include_known_ids: %w[1 true].include?(params[:known_ids].to_s)
    )
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Project not found' }, status: :not_found
  end

  # The authenticated user's own time entries for a date range (issue #89):
  # powers a "my time today / this week" summary. Own-entries by definition -
  # a user_id other than "me" (or the caller's own id) is refused rather than
  # silently reinterpreted. Reads delegate to TimeEntry.visible, so a role
  # whose time_entries_visibility forbids even own entries gets an empty
  # list, exactly as in the Redmine UI.
  def time_entries
    if params[:user_id].present? &&
       !['me', User.current.id.to_s].include?(params[:user_id].to_s)
      return render json: {
        error: 'only user_id=me is supported: this endpoint serves the ' \
               'authenticated user\'s own time entries'
      }, status: :bad_request
    end

    from = parse_iso_date(:from)
    return if performed? # a malformed date already rendered the 400

    to = parse_iso_date(:to)
    return if performed?

    scope = TimeEntry.visible.where(user: User.current)
    if params[:project_id].present?
      project = find_visible_project(params[:project_id])
      return unless integration_allowed?(project)

      scope = scope.where(project: project)
    else
      return unless integration_allowed_globally?

      scope = scope.where(project_id: time_entry_project_ids)
    end
    scope = scope.where(issue_id: params[:issue_id]) if params[:issue_id].present?
    scope = scope.where(spent_on: from..) if from
    scope = scope.where(spent_on: ..to) if to

    render json: RedmineGttSync::TimeEntries.index(
      scope, limit: TIME_ENTRIES_LIMIT, user: User.current
    )
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Project not found' }, status: :not_found
  end

  # Log time on an issue (issue #89), with core semantics throughout: the
  # entry is created exactly as Redmine's own timelog controller creates it
  # (author and user are the authenticated user, spent_on defaults to the
  # user's today), attributes flow through safe_attributes, and the gate is
  # Issue#time_loggable? (:log_time plus the closed-issues setting). Logging
  # for someone else is out of the contract's scope by design, so the entry's
  # user is pinned to the caller even for roles that could reassign it.
  #
  # An optional Idempotency-Key header makes the request safe to repeat: see
  # GttSyncTimeEntryKey. Requests without it are handled as they always were.
  def create_time_entry
    issue = Issue.visible.find(params[:id])
    return unless integration_allowed?(issue.project)

    key = request.headers['Idempotency-Key']
    if key && !key.match?(GttSyncTimeEntryKey::FORMAT)
      return render json: {
        error: 'Idempotency-Key must be 1 to 255 printable ASCII characters without spaces'
      }, status: :bad_request
    end
    if key && !GttSyncTimeEntryKey.available?
      return render json: {
        error: 'Idempotency-Key needs the migrations of this plugin, which have not been run'
      }, status: :service_unavailable
    end

    # Before the check below: the issue may have been closed since the first
    # request, and a refusal would read as "your time was not logged".
    return if key && repeated_time_entry?(issue, key)

    unless issue.time_loggable?(User.current)
      return render json: {
        error: 'You are not allowed to log time on this issue.'
      }, status: :forbidden
    end

    entry = TimeEntry.new(project: issue.project, issue: issue,
                          author: User.current, user: User.current,
                          spent_on: User.current.today)
    # The ownership keys are decided here, not by the caller: TimeEntry marks
    # user_id/issue_id/project_id safe, and assigning them sets @invalid_*
    # ivars that validation later rejects - re-pinning the associations
    # afterwards does NOT clear those, so a caller-supplied user_id turned
    # into a 422 for a user who was allowed to log time all along.
    attributes = params[:time_entry].presence || params
    if (problem = RedmineGttSync::RequestParams.time_entry_error(attributes))
      return render json: { error: problem }, status: :bad_request
    end

    attributes = attributes
                 .except(:user_id, :issue_id, :project_id, :id,
                         :controller, :action, :format)
    entry.safe_attributes = attributes
    entry.user = User.current
    entry.issue = issue
    entry.project = issue.project

    saved = key ? GttSyncTimeEntryKey.save_with_entry(entry, key, time_entry_fingerprint(issue)) : entry.save
    if saved
      render json: RedmineGttSync::TimeEntries.entry_hash(entry, User.current),
             status: :created
    else
      render json: { 'errors' => entry.errors.full_messages },
             status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Issue not found' }, status: :not_found
  rescue ActiveRecord::RecordNotUnique
    # The same request arrived twice at the same time, and the other one won.
    raise unless key && repeated_time_entry?(issue, key)
  end

  # Publishes the authenticated user's current location. Always the caller's
  # own user (no id in the path): a client can never move someone else's pin,
  # regardless of its permissions.
  def publish_location
    # "The caller's own location" is meaningless for the anonymous principal,
    # and use_gtt_sync may legitimately be granted to Anonymous (see init.rb),
    # so a login is required before the integration gate is even consulted.
    return require_login unless User.current.logged?

    # No per-project permission (the user's own data), but the integration
    # gate still applies: a user with no gtt_sync access anywhere is not a
    # client of this contract. It also restores OAuth scope narrowing, which
    # Redmine only applies to actions that check a permission - without this,
    # a token issued with a single read scope could still move the pin.
    unless RedmineGttSync.usable_by?(User.current)
      return render json: {
        error: 'You are not allowed to use the GTT Sync integration.'
      }, status: :forbidden
    end

    payload = params[:location].presence || params[:geojson].presence
    payload = payload.to_unsafe_h if payload.respond_to?(:to_unsafe_h)
    ok, error = RedmineGttSync::UserLocations.publish(User.current, payload)

    if ok
      render json: RedmineGttSync::UserLocations.location_hash(User.current.reload)
    else
      render json: { 'errors' => [error] }, status: :unprocessable_entity
    end
  end

  # The project members' latest locations, for assigning whoever is nearby.
  # Gated by :view_user_locations on this project, so it is off unless a role
  # was deliberately granted it.
  def user_locations
    # Same resolution as every other project-scoped action: Project.visible,
    # so a project the caller cannot see is a 404 like a missing one and the
    # response never confirms a private project's existence. It also accepts
    # an identifier, not just a numeric id.
    project = find_visible_project(params[:id])
    # Only the integration gate: this endpoint exposes people's positions, not
    # issue data, so requiring :view_issues here would be stricter than the
    # data warrants. :view_user_locations below is the real gate.
    return unless module_allowed?(project)

    unless User.current.allowed_to?(:view_user_locations, project)
      return render json: {
        error: 'You are not allowed to view user locations in this project.'
      }, status: :forbidden
    end

    render json: RedmineGttSync::UserLocations.index(project, User.current)
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Project not found' }, status: :not_found
  end

  private

  # Only the parameters an endpoint reads from its address: a POST body has its
  # own checks, and a client may send a field there that this contract ignores.
  def require_scalar_params
    names = request.get? || request.head? ? SCALAR_PARAMS : %i[id]
    bad = names.find { |name| !RedmineGttSync::RequestParams.scalar?(params[name]) }
    return unless bad

    render json: { error: "#{bad} must be one plain value" }, status: :bad_request
  end

  # A key, token or password that Redmine does not accept leaves the request
  # anonymous instead of refusing it. On an instance that anonymous users may
  # read, the answer would then be a 200 describing what the public sees: often
  # an empty bundle and an empty known_ids, which a client reads as "all your
  # issues are gone" and applies to its local copy. Say 401 instead.
  def require_accepted_credentials
    return if User.current.logged?

    # An empty one counts: the client meant to identify itself.
    sent = params.values_at(:key, :access_token, :bearer_token) <<
           request.headers['X-Redmine-API-Key'] << request.authorization.presence
    deny_credentials('The credentials were not accepted.') if sent.any?
  end

  def deny_credentials(message)
    response.headers['WWW-Authenticate'] = 'Basic realm="Redmine API"'
    render json: { error: message }, status: :unauthorized
    false
  end

  # Actions that touch no issue data, and so need no view_issues scope.
  LOCATION_ACTIONS = %w[publish_location user_locations].freeze

  # The scopes every request of this contract needs from an OAuth token. Checked
  # before anything is looked up, because a missing scope otherwise has a
  # different face on every route and Redmine version: a 403, a 404 ("deleted"
  # to a client) or an empty list.
  def require_token_scopes
    needed = LOCATION_ACTIONS.include?(action_name) ? [:use_gtt_sync] : %i[use_gtt_sync view_issues]
    # TimeEntry.visible applies token scopes only since Redmine 6.1.6 and 7.0.3.
    needed << :view_time_entries if action_name == 'time_entries'
    return if token_carries?(*needed)

    missing = needed.reject { |scope| token_carries?(scope) }
    render json: {
      error: "The access token does not carry the scope #{missing.join(' ')}."
    }, status: :forbidden
  end

  # Whether this request's credential reaches every one of +scopes+. Only an
  # OAuth token is limited; one with the admin scope acts as the administrator
  # it belongs to (User#admin? is false for any other token).
  def token_carries?(*scopes)
    return true if !User.current.authorized_by_oauth? || User.current.admin?

    granted = Doorkeeper.authenticate(request)&.scopes.to_a.map(&:to_sym)
    (scopes - granted).empty?
  end

  # Answers a request whose key is known already, and says whether it did. Only
  # with the permission to log time here, like the first request; without it the
  # normal refusal follows.
  def repeated_time_entry?(issue, key)
    return false unless User.current.allowed_to?(:log_time, issue.project)

    record = GttSyncTimeEntryKey.recorded(User.current, key)
    return false unless record

    if record.fingerprint != time_entry_fingerprint(issue)
      render json: { 'errors' => ['This Idempotency-Key was used for a different time entry.'] },
             status: :unprocessable_entity
    elsif (entry = record.entry_in(issue.project_id))
      render json: RedmineGttSync::TimeEntries.entry_hash(entry, User.current)
    else
      render json: { error: 'This time was logged, but the entry was deleted or moved since.' },
             status: :gone
    end
    true
  end

  # What a time entry is made of, taken from where create_time_entry takes it.
  # Credentials and unknown parameters stay out: a retry may differ in those.
  TIME_ENTRY_FIELDS = %i[hours activity_id spent_on comments
                         custom_fields custom_field_values].freeze

  def time_entry_fingerprint(issue)
    attributes = params[:time_entry].presence || params
    fields = attributes.is_a?(ActionController::Parameters) ? attributes.slice(*TIME_ENTRY_FIELDS) : nil
    GttSyncTimeEntryKey.fingerprint(issue.id, fields&.to_unsafe_h)
  end

  # ISO 8601 date param, or nil when absent; a present-but-malformed value is
  # a client error, not a silent full-range query.
  def parse_iso_date(key)
    raw = params[key].presence
    return nil unless raw

    date = Date.iso8601(raw)
    raise Date::Error unless RedmineGttSync::RequestParams::YEARS.cover?(date.year)

    date
  rescue ArgumentError
    render json: {
      error: "#{key} must be an ISO 8601 date (YYYY-MM-DD)"
    }, status: :bad_request
    nil
  end

  # The unscoped time-entry index needs BOTH integration_allowed? gates pushed
  # into the query: TimeEntry.visible enforces view_time_entries (not
  # view_issues), while the serialized entries carry issue subjects - so
  # without the view_issues intersection, the unscoped branch would hand out
  # issue data the project_id branch correctly refuses with a 403.
  def time_entry_project_ids
    gtt_sync_project_ids & Project.allowed_to(User.current, :view_issues).ids
  end

  # Ids of projects where the current user may use the integration
  # (use_gtt_sync is project-scoped, and Project.allowed_to already factors in
  # module enablement + role, so even an admin only gets module-enabled ones).
  # Not memoized: each action needs it at most once, and cached ids would go
  # stale within a request lifecycle that changes memberships (tests do).
  def gtt_sync_project_ids
    Project.allowed_to(User.current, :use_gtt_sync).ids
  end

  # The projects whose bundle this user could load one by one, by name: the same
  # two permissions, and view_project, without which a token finds no project.
  def readable_projects
    return [] unless token_carries?(:view_project)

    Project.allowed_to(User.current, :view_issues)
           .where(id: gtt_sync_project_ids).order(:name, :id).to_a
  end

  # Where the user may create issues. The token is asked as well, because some
  # Redmine versions leave its scopes out of Project.allowed_to.
  def creatable_project_ids
    return [] unless token_carries?(:add_issues)

    Project.allowed_to(User.current, :add_issues).ids.to_set
  end

  # The gate of the cross-project branches (no project_id / no query). They
  # scope their data by gtt_sync_project_ids; this decides whether an empty
  # result is an answer or an error. A client removes its local issues on an
  # empty known_ids, so "nothing here" is only said to someone we know.
  def integration_allowed_globally?
    if gtt_sync_project_ids.empty?
      # No integration projects at all: for a user, the empty payload IS the
      # answer. A request without credentials more likely lost them on the way.
      return true if User.current.logged?

      return deny_credentials('Sign in to use the GTT Sync integration.')
    end
    return true if Project.allowed_to(User.current, :view_issues)
                          .exists?(id: gtt_sync_project_ids)

    # The user may use the integration, but may not read issues in any project
    # that has it.
    deny_integration
  end

  # Keep to issues in gtt_sync-enabled projects, matching on project_id (no
  # per-issue project load). For the cross-project saved-query case, where the
  # issue set is already an in-memory array.
  def filter_issues_by_gtt_sync(issues)
    allowed = gtt_sync_project_ids.to_set
    issues.select { |issue| allowed.include?(issue.project_id) }
  end

  # Preload the associations the bundle summary serializes, so a large result
  # doesn't fan out into per-issue N+1 queries. Takes an array (query.issues /
  # *.to_a), so a relation preload won't do.
  def preload_issue_associations(issues)
    ActiveRecord::Associations::Preloader.new(
      records: issues,
      associations: RedmineGttSync::ProjectBundle::SUMMARY_ASSOCIATIONS
    ).call
  end

  # The full-document endpoints serialize the rich sections on top of the
  # summary fields, so batch document builds also preload journals (with users
  # and change details), attachments, changesets and relations - otherwise a
  # 100-issue batch fans out into hundreds of per-issue queries.
  def preload_document_associations(issues)
    ActiveRecord::Associations::Preloader.new(
      records: issues,
      associations: [
        :status,
        { changesets: { repository: :project } },
        { journals: %i[user details] },
        { attachments: :author },
        # Issue#blocked? reads these when the allowed statuses are worked out.
        { relations_to: { issue_from: :status } }
      ]
    ).call
    Journal.preload_journals_details_custom_fields(issues.flat_map(&:journals))
    # Issue#relations runs its own query and ignores preloaded associations;
    # this is Redmine's way to fill it for many issues at once.
    Issue.load_visible_relations(issues, User.current)
    ActiveRecord::Associations::Preloader.new(
      records: issues.flat_map(&:relations),
      associations: { issue_from: :project, issue_to: :project }
    ).call
    preload_issue_associations(issues)
  end

  # Governance gate: integration access requires BOTH
  # - :use_gtt_sync (which already encompasses the gtt_sync module being enabled:
  #   Redmine gates module-scoped permissions, and even admins don't bypass a
  #   disabled module), AND
  # - :view_issues, since these endpoints expose issue data — a role with
  #   use_gtt_sync but not view_issues must not receive project/issue payloads.
  # The project is visible either way, so this is a 403 (not 404). Composes on
  # top of each action's own visibility scoping.
  def integration_allowed?(project)
    return false unless module_allowed?(project)
    return true if User.current.allowed_to?(:view_issues, project)

    deny_integration
  end

  # The integration gate alone, for endpoints that expose no issue data (user
  # locations). Split out so each endpoint asks for exactly what its payload
  # justifies instead of inheriting a stricter check.
  def module_allowed?(project)
    return true if User.current.allowed_to?(:use_gtt_sync, project)

    deny_integration
  end

  def deny_integration
    render json: {
      error: 'GTT integration is not enabled for this project or your role.'
    }, status: :forbidden
    false
  end

  # Resolve a project by id or identifier within the user's visibility, or raise
  # RecordNotFound (a hidden project is indistinguishable from a missing one).
  def find_visible_project(param)
    key = param.to_s
    project = Project.visible.find_by(identifier: key)
    project ||= Project.visible.find_by(id: key) if key.match?(/\A\d+\z/)
    project || raise(ActiveRecord::RecordNotFound)
  end

  # The instance's canonical origin (not the request host), so IRIs are stable
  # regardless of how the request arrived.
  def canonical_base_url
    RedmineGttSync.canonical_base_url
  end
end
