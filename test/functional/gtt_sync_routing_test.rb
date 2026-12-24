# frozen_string_literal: true

require_relative '../test_helper'

# The contract through the full stack: routing, authentication by header, and
# parameter parsing. The controller tests sign in through a session and skip
# the router, so they cannot see any of this.
class GttSyncRoutingTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows, :time_entries

  # Every GET endpoint of the contract, with parameters that make it succeed.
  GET_PATHS = {
    '/gtt_sync/capabilities' => {},
    '/gtt_sync/issues' => { ids: '1' },
    '/gtt_sync/issues/1' => {},
    '/gtt_sync/changes' => { since: '2000-01-01T00:00:00Z' },
    '/gtt_sync/bundle' => {},
    '/gtt_sync/projects/ecookbook/bundle' => {},
    '/gtt_sync/projects/ecookbook/schema' => {},
    '/gtt_sync/time_entries' => {},
    '/gtt_sync/projects/ecookbook/user_locations' => {}
  }.freeze

  POST_PATHS = %w[/gtt_sync/issues/1/time_entries /gtt_sync/users/me/location].freeze

  setup do
    Setting.rest_api_enabled = '1'
    project = Project.find(1)
    project.enabled_module_names = project.enabled_module_names | ['gtt_sync']
    Role.find(1).add_permission!(:use_gtt_sync, :view_user_locations, :log_time)
    @headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
  end

  # Released clients use both forms: QTask adds .json, the mobile app does not.
  test 'every endpoint answers JSON with and without the .json suffix' do
    GET_PATHS.each do |path, params|
      ['', '.json'].each do |suffix|
        get "#{path}#{suffix}", params: params, headers: @headers
        assert_response :success, "#{path}#{suffix}"
        assert_match(/json/, response.media_type, "#{path}#{suffix}")
        assert_kind_of Hash, JSON.parse(response.body)
      end
    end
  end

  test 'any other format suffix is no route' do
    %w[html xml atom js].each do |format|
      GET_PATHS.each do |path, params|
        get "#{path}.#{format}", params: params, headers: @headers
        assert_response :not_found, "#{path}.#{format}"
      end
      POST_PATHS.each do |path|
        post "#{path}.#{format}", params: {}, headers: @headers
        assert_response :not_found, "#{path}.#{format}"
      end
    end
  end

  test 'a format in the query string does not turn off API authentication' do
    log_user('jsmith', 'jsmith')
    Setting.login_required = '1'

    get '/gtt_sync/issues/1', params: { format: 'html' }

    # The browser session must not authenticate the contract.
    assert_response :unauthorized
  end

  test 'a browser session does not authenticate the contract' do
    log_user('jsmith', 'jsmith')
    Setting.login_required = '1'

    %w[/gtt_sync/issues/1 /gtt_sync/issues/1.json].each do |path|
      get path
      assert_response :unauthorized, path
    end
  end

  # --- malformed parameters ---

  # Each of these answered 500, or a success for something nobody asked for.
  MALFORMED = [
    '/gtt_sync/time_entries?from[]=2026-01-01',
    '/gtt_sync/time_entries?to[a]=2026-01-01',
    '/gtt_sync/time_entries?from=-9999-01-01',
    '/gtt_sync/time_entries?issue_id[a]=1',
    '/gtt_sync/time_entries?issue_id=1%00',
    '/gtt_sync/bundle?query_id[]=1',
    '/gtt_sync/projects/1/bundle?query_id[]=1',
    '/gtt_sync/projects/a%00b/bundle',
    '/gtt_sync/projects/a%00b/user_locations',
    '/gtt_sync/changes?since=999999-01-01T00:00:00Z',
    '/gtt_sync/changes?since=-9999-01-01T00:00:00Z',
    '/gtt_sync/changes?since=0001-01-01T00:00:00%2B09:00',
    '/gtt_sync/changes?since=2026-01-01T00:00:00Z/99999999999999999999999999',
    '/gtt_sync/changes?since=2026-01-01T00:00:00Z/0x1',
    '/gtt_sync/changes?since[]=2026-01-01T00:00:00Z',
    '/gtt_sync/changes?since=2026-01-01T00:00:00Z&project_id[]=1',
    '/gtt_sync/changes?since=2026-01-01T00:00:00Z&project_id=%00',
    '/gtt_sync/issues?ids=0x1',
    '/gtt_sync/issues?ids[]=1',
    '/gtt_sync/issues/1%00'
  ].freeze

  test 'malformed query parameters are a 400 with a JSON message' do
    MALFORMED.each do |path|
      get path, headers: @headers
      assert_response :bad_request, path
      assert response.parsed_body['error'].present?, path
    end
  end

  test 'ids are decimal: a leading zero does not select another issue' do
    get '/gtt_sync/issues', params: { ids: '010' }, headers: @headers

    assert_response :success
    # Read as octal this would be issue 8.
    assert_not_includes response.parsed_body['issues'].map { |i| i['identifier'] }, 8
  end

  test 'malformed time entry payloads are a 400 and write nothing' do
    valid = { hours: 1, activity_id: TimeEntryActivity.active.first.id }
    payloads = [
      { time_entry: 'x' }, { time_entry: [1] }, { time_entry: 5 },
      valid.merge(hours: [1]), valid.merge(hours: { a: 1 }), valid.merge(hours: '1e999'),
      valid.merge(hours: "#{'9' * 400}h"), valid.merge(hours: ('9' * 400).to_i),
      valid.merge(hours: 1e307), valid.merge(custom_field_values: { '1' => { a: 1 } }),
      valid.merge(activity_id: [1]), valid.merge(spent_on: ['2026-01-01']),
      valid.merge(spent_on: '-9999-01-01'), valid.merge(spent_on: '9999999-01-01'),
      valid.merge(comments: ['a']), valid.merge(comments: "a\u0000b"),
      valid.merge(custom_fields: 'x'), valid.merge(custom_fields: ['x']),
      valid.merge(custom_fields: { a: 1 }), valid.merge(custom_field_values: 'x'),
      valid.merge(custom_field_values: { '1' => "a\u0000b" }),
      { time_entry: valid.merge(hours: [1]) }
    ]
    assert_no_difference 'TimeEntry.count' do
      payloads.each do |payload|
        post '/gtt_sync/issues/1/time_entries', params: payload, headers: @headers, as: :json
        assert_response :bad_request, payload.inspect
        assert response.parsed_body['error'].present?, payload.inspect
      end
    end
  end

  test 'the first and the last accepted time are readable in every time zone' do
    # Some clients send the smallest time they know for "from the beginning".
    ['UTC', 'Asia/Tokyo', 'America/Los_Angeles'].each do |zone|
      Time.use_zone(zone) do
        %w[0001-01-01T00:00:00Z 9999-12-31T23:59:59Z].each do |time|
          get "/gtt_sync/changes?since=#{time}", headers: @headers
          assert_response :success, "#{zone} #{time}"
        end
      end
    end
  end

  test 'a text too long to be a date is a validation message, not an error' do
    post '/gtt_sync/issues/1/time_entries',
         params: { hours: 1, activity_id: 9, spent_on: '1' * 200 },
         headers: @headers, as: :json

    assert_response :unprocessable_entity
  end

  # An unknown token is Redmine's to judge: the answer is its validation
  # message, not a 400 about the shape.
  test 'the token object of a file field reaches Redmine' do
    field = TimeEntryCustomField.create!(name: 'Receipt', field_format: 'attachment')
    [{ custom_fields: [{ id: field.id, value: { token: '1.none' } }] },
     { custom_field_values: { field.id.to_s => { token: '1.none' } } }].each do |fields|
      post '/gtt_sync/issues/1/time_entries',
           params: { hours: 1, activity_id: 9 }.merge(fields), headers: @headers, as: :json
      assert_response :unprocessable_entity
      assert_equal ['Receipt is invalid'], response.parsed_body['errors']
    end
  end

  test 'the payload shapes Redmine understands still create an entry' do
    field = TimeEntryCustomField.create!(name: 'Vehicle', field_format: 'string')
    valid = { hours: 1, activity_id: TimeEntryActivity.active.first.id }
    [
      valid, valid.merge(hours: '1:30'), valid.merge(comments: nil),
      valid.merge(custom_fields: [{ id: field.id, value: 'Van' }]),
      valid.merge(custom_field_values: { field.id.to_s => 'Van' }),
      { time_entry: valid }
    ].each do |payload|
      assert_difference 'TimeEntry.count', 1, payload.inspect do
        post '/gtt_sync/issues/1/time_entries', params: payload, headers: @headers, as: :json
        assert_response :created, payload.inspect
      end
    end
  end

  test 'unreadable hours stay a validation message from Redmine' do
    post '/gtt_sync/issues/1/time_entries',
         params: { hours: 'abc', activity_id: TimeEntryActivity.active.first.id },
         headers: @headers, as: :json

    assert_response :unprocessable_entity
    assert response.parsed_body['errors'].any?
  end
end
