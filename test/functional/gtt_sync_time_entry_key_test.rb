# frozen_string_literal: true

require_relative '../test_helper'

# Idempotency-Key on a new time entry: a client that got no answer sends the
# request again, and its time must be logged once.
class GttSyncTimeEntryKeyTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows

  BODY = { hours: 1.5, activity_id: 9, spent_on: '2026-01-02', comments: 'Fence' }.freeze

  setup do
    Setting.rest_api_enabled = '1'
    Setting.notified_events = []
    @project = Project.find(1)
    @project.enable_module!(:gtt_sync)
    Role.find(1).update!(permissions: %i[view_issues use_gtt_sync log_time])
    Role.find(2).update!(permissions: %i[view_issues use_gtt_sync log_time])
  end

  def log_time(key: 'k-1', user: 2, issue: 1, body: BODY, path: '')
    headers = { 'X-Redmine-API-Key' => User.find(user).api_key }
    headers['Idempotency-Key'] = key if key
    post "/gtt_sync/issues/#{issue}/time_entries#{path}", headers: headers, params: body, as: :json
    response.parsed_body
  end

  test 'a repeated request returns the first entry and logs nothing' do
    first = log_time
    assert_response :created
    assert_no_difference(['TimeEntry.count', 'GttSyncTimeEntryKey.count']) do
      assert_equal first, log_time
      assert_response :success
      assert_equal 200, response.status
    end
  end

  test 'the order of the attributes and a nested body make no difference' do
    first = log_time
    assert_equal first['id'], log_time(body: BODY.to_a.reverse.to_h)['id']
    assert_equal first['id'], log_time(body: { time_entry: BODY })['id']
  end

  test 'without a key every request logs time, as before' do
    assert_difference('TimeEntry.count', 2) do
      assert_no_difference('GttSyncTimeEntryKey.count') { 2.times { log_time(key: nil) } }
    end
    assert_response :created
  end

  test 'another key logs another entry' do
    assert_difference('TimeEntry.count', 2) { %w[a b].each { |key| log_time(key: key) } }
  end

  test 'a key used for something else is refused and logs nothing' do
    log_time
    assert_no_difference('TimeEntry.count') do
      assert_match(/different/, log_time(body: BODY.merge(hours: 2))['errors'].sole)
      assert_response :unprocessable_entity
      log_time(issue: 3)
      assert_response :unprocessable_entity
    end
  end

  test 'two users with the same key do not meet' do
    first = log_time
    second = log_time(user: 3)
    assert_response :created
    assert_not_equal first['id'], second['id']
    assert_equal 3, TimeEntry.find(second['id']).user_id
  end

  test 'a refused entry does not use up its key' do
    assert_no_difference('GttSyncTimeEntryKey.count') { log_time(body: { comments: 'no hours' }) }
    assert_response :unprocessable_entity
    log_time
    assert_response :created
  end

  test 'a repeated request is answered although the issue is closed now' do
    Setting.timelog_accept_closed_issues = '0' if Setting.respond_to?(:timelog_accept_closed_issues)
    first = log_time
    Issue.find(1).update_columns(status_id: 5, closed_on: Time.current)
    assert_equal first['id'], log_time['id']
    assert_response :success
  end

  test 'a repeated request needs the permission to log time' do
    log_time
    Role.find(1).remove_permission!(:log_time)
    log_time
    assert_response :forbidden
  end

  test 'a deleted, reassigned or moved entry is a 410 and is not logged again' do
    { 'deleted' => :destroy!.to_proc,
      'reassigned' => ->(entry) { entry.update_columns(user_id: 3) },
      'moved' => ->(entry) { entry.update_columns(project_id: 2, issue_id: 4) } }.each do |key, change|
      change.call(TimeEntry.find(log_time(key: key)['id']))
      assert_no_difference('TimeEntry.count', key) { log_time(key: key) }
      assert_response :gone, key
    end
  end

  test 'a malformed key is a 400' do
    ['', 'a b', 'x' * 256, "caf\xC3\xA9"].each do |key|
      assert_no_difference('TimeEntry.count') { log_time(key: key) }
      assert_response :bad_request, key.inspect
    end
  end

  test 'a request that loses the race for its key gets the entry of the winner' do
    first = log_time
    record = GttSyncTimeEntryKey.sole
    # The second request looked before the first one had committed.
    GttSyncTimeEntryKey.stubs(:recorded).returns(nil, record)
    assert_no_difference('TimeEntry.count') { assert_equal first, log_time }
    assert_equal 200, response.status
  end

  test 'keys are forgotten after 90 days' do
    log_time(key: 'old', user: 3)
    log_time(key: 'recent')
    GttSyncTimeEntryKey.find_by!(key: 'old').update_columns(created_at: 91.days.ago)
    GttSyncTimeEntryKey.find_by!(key: 'recent').update_columns(created_at: 89.days.ago)
    log_time(key: 'new')
    assert_equal %w[new recent], GttSyncTimeEntryKey.order(:key).pluck(:key)
  end

  test 'the probe says whether the server knows the header' do
    get '/gtt_sync/capabilities'
    assert_equal true, response.parsed_body['capabilities']['time_entry_idempotency_key']
    GttSyncTimeEntryKey.stubs(:available?).returns(false)
    get '/gtt_sync/capabilities'
    assert_equal false, response.parsed_body['capabilities']['time_entry_idempotency_key']
  end

  test 'before the migration only requests with a key are refused' do
    GttSyncTimeEntryKey.stubs(:available?).returns(false)
    assert_no_difference('TimeEntry.count') { log_time }
    assert_response :service_unavailable
    assert_difference('TimeEntry.count', 1) { log_time(key: nil) }
  end

  test 'values in the address count, credentials and unknown ones do not' do
    first = log_time(path: '?hours=1')
    assert_equal 1.0, first['hours']
    assert_equal first['id'], log_time(path: '?hours=1&attempt=2')['id']
    assert_no_difference('TimeEntry.count') { log_time(path: '?hours=2') }
    assert_response :unprocessable_entity
  end
end
