# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

# A transaction that stays open longer than the settle lag (the copy of a large
# project) commits rows whose updated_on is already in the past. The feed
# must not hand out a cursor beyond them before they are visible.
class RedmineGttSyncChangeFeedOpenWriteTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :issue_statuses, :issues, :enumerations

  setup do
    # Redmine's test helper stops the clock at the start of the run, but the
    # database clock keeps going, and this test compares the two.
    travel_back
    config = Issue.connection_db_config.configuration_hash
    # A second session, because the test itself runs inside one transaction.
    @other = PG.connect(
      host: config[:host], port: config[:port], dbname: config[:database],
      user: config[:username], password: config[:password]
    )
    @epoch = RedmineGttSync::ChangeFeed::Cursor.new(Time.utc(2000, 1, 1), 0)
  end

  teardown do
    @other.close
  end

  def feed_ids
    feed = RedmineGttSync::ChangeFeed.build(
      Issue.where(id: 1), @epoch, user: User.find(1)
    )
    feed['issues'].map { |issue| issue['id'] }
  end

  # Without the settle lag a test need not wait for it.
  def without_lag(&block)
    stub_const(RedmineGttSync::ChangeFeed, :SETTLE_LAG_SECONDS, 0, &block)
  end

  def test_rows_newer_than_an_open_write_wait_for_it
    @other.exec('BEGIN')
    @other.exec('SELECT pg_current_xact_id()') # what the first write does
    Issue.find(1).update_column(:updated_on, Time.current)
    sleep 0.05

    without_lag do
      assert_equal [], feed_ids

      @other.exec('COMMIT')
      # Inside a transaction PostgreSQL reads the session list only once. A
      # request has no surrounding transaction; this test does.
      Issue.connection.execute('SELECT pg_stat_clear_snapshot()')
      assert_equal [1], feed_ids
    end
  end

  def test_the_database_clock_does_not_matter
    # The application's clock runs an hour behind the database's.
    @other.exec('BEGIN')
    @other.exec('SELECT pg_current_xact_id()')
    travel(-1.hour) do
      Issue.find(1).update_column(:updated_on, Time.current)
      without_lag { assert_equal [], feed_ids }
    end
  end

  def test_a_refused_look_at_the_sessions_keeps_the_feed_running
    Issue.find(1).update_column(:updated_on, 1.hour.ago)

    # A real SQL error, which would end the transaction around this test.
    stub_const(RedmineGttSync::ChangeFeed, :OPEN_WRITE_LIMIT_SECONDS, 'x') do
      assert_equal [1], feed_ids
    end
  end

  def test_an_open_transaction_that_only_reads_does_not_hold_the_feed_back
    @other.exec('BEGIN')
    @other.exec('SELECT 1')
    Issue.find(1).update_column(:updated_on, Time.current)
    sleep 0.05

    without_lag { assert_equal [1], feed_ids }
  end

  def test_an_open_write_does_not_hold_back_older_rows
    @other.exec('BEGIN')
    @other.exec('SELECT pg_current_xact_id()')
    Issue.find(1).update_column(:updated_on, 1.hour.ago)

    assert_equal [1], feed_ids
  end
end
