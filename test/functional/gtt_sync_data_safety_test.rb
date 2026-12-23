# frozen_string_literal: true

require_relative '../test_helper'

# Answers a client would act on by deleting or losing local data. known_ids is
# the list a client reconciles against: whatever is missing from it is removed
# from the device. So a problem with the credential must be an error, never a
# short or empty list.
class GttSyncDataSafetyTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows

  FEED = '/gtt_sync/changes?since=2000-01-01T00:00:00Z&known_ids=1'

  # Every address that needs a credential.
  PROTECTED = [
    FEED, '/gtt_sync/bundle', '/gtt_sync/projects/ecookbook/bundle',
    '/gtt_sync/projects/ecookbook/schema', '/gtt_sync/issues/1',
    '/gtt_sync/issues?ids=1', '/gtt_sync/time_entries',
    '/gtt_sync/projects/ecookbook/user_locations'
  ].freeze

  setup do
    Setting.rest_api_enabled = '1'
    Setting.login_required = '0'
    Project.find(1).enable_module!(:gtt_sync)
    Role.find(1).update!(permissions: %i[view_issues use_gtt_sync])
  end

  def token_with(scopes, user_id: 2)
    application = Doorkeeper::Application.create!(
      name: 'Data safety test', redirect_uri: 'http://127.0.0.1:7070/',
      scopes: scopes.join(' '), confidential: false
    )
    token = Doorkeeper::AccessToken.create!(
      application: application, resource_owner_id: user_id,
      scopes: scopes.join(' '), expires_in: 3600
    )
    { 'Authorization' => "Bearer #{token.plaintext_token || token.token}" }
  end

  def basic(user, password)
    { 'Authorization' => ActionController::HttpAuthentication::Basic.encode_credentials(user, password) }
  end

  # --- credentials Redmine does not accept ---

  test 'an unknown credential is a 401, never an empty answer' do
    [{ 'X-Redmine-API-Key' => 'no-such-key' },
     { 'Authorization' => 'Bearer no-such-token' },
     basic('jsmith', 'wrong')].each do |headers|
      PROTECTED.each do |path|
        get path, headers: headers
        assert_response :unauthorized, "#{headers} #{path}"
        assert_not response.parsed_body.key?('known_ids')
      end
    end
  end

  test 'the key of a locked user is a 401' do
    key = User.find(2).api_key
    User.find(2).lock!

    get FEED, headers: { 'X-Redmine-API-Key' => key }

    assert_response :unauthorized
  end

  test 'a valid key is a 401 while the REST API is switched off' do
    key = User.find(2).api_key
    Setting.rest_api_enabled = '0'

    get FEED, headers: { 'X-Redmine-API-Key' => key }

    assert_response :unauthorized
  end

  test 'a write with an unknown key is refused' do
    assert_no_difference 'TimeEntry.count' do
      post '/gtt_sync/issues/1/time_entries', params: { hours: 1 }, as: :json,
                                              headers: { 'X-Redmine-API-Key' => 'no-such-key' }
    end
    assert_response :unauthorized
  end

  test 'accepted credentials work in every form' do
    [{ 'X-Redmine-API-Key' => User.find(2).api_key },
     basic('jsmith', 'jsmith'),
     token_with(%i[view_issues use_gtt_sync])].each do |headers|
      get FEED, headers: headers
      assert_response :success, headers.keys.first
      assert_includes response.parsed_body['known_ids'], 1
    end
  end

  test 'a request without credentials still reads what is public' do
    Role.anonymous.update!(permissions: %i[view_issues use_gtt_sync])

    get FEED

    assert_response :success
    assert_includes response.parsed_body['known_ids'], 1
  end

  test 'the capabilities probe answers whatever the credential' do
    get '/gtt_sync/capabilities', headers: { 'X-Redmine-API-Key' => 'no-such-key' }

    assert_response :success
  end

  # --- OAuth tokens that miss a scope ---

  test 'a token without a needed scope is a 403, never an empty list' do
    [%i[view_issues], %i[use_gtt_sync], %i[view_project]].each do |scopes|
      headers = token_with(scopes)
      [FEED, '/gtt_sync/bundle', '/gtt_sync/issues?ids=1',
       '/gtt_sync/time_entries'].each do |path|
        get path, headers: headers
        assert_response :forbidden, "#{scopes} #{path}"
      end
    end
  end

  test 'an administrator token is held to its scopes unless it has admin' do
    get FEED, headers: token_with(%i[view_issues], user_id: 1)
    assert_response :forbidden

    get FEED, headers: token_with(%i[admin], user_id: 1)
    assert_response :success
    assert_includes response.parsed_body['known_ids'], 1
  end

  test 'a user who has no integration project gets the empty answer' do
    # Not an error: this account really has nothing here.
    Role.find(1).update!(permissions: %i[view_issues])

    get FEED, headers: { 'X-Redmine-API-Key' => User.find(2).api_key }

    assert_response :success
    assert_equal [], response.parsed_body['known_ids']
  end

  # --- from a bundle to the feed ---

  test 'a bundle carries the token its first feed request starts from' do
    headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
    ['/gtt_sync/bundle', '/gtt_sync/projects/ecookbook/bundle'].each do |path|
      Issue.find(1).update_column(:updated_on, 1.day.ago)
      get path, headers: headers
      token = response.parsed_body['next_since']
      assert token.present?, path

      # Committed while the bundle was being read, with an earlier timestamp.
      Issue.find(1).update_column(:updated_on, 5.seconds.ago)
      travel_to(1.minute.from_now) do
        get '/gtt_sync/changes', params: { since: token }, headers: headers
      end
      assert_equal [1], response.parsed_body['issues'].map { |i| i['id'] }, path
    end
  end

  test 'a first sync from a clock that runs ahead does not skip changes' do
    headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
    get '/gtt_sync/changes', headers: headers, params: {
      since: 10.minutes.from_now.utc.iso8601
    }
    assert_equal [], response.parsed_body['issues']
    token = response.parsed_body['next_since']

    travel_to(1.minute.from_now) { Issue.find(1).touch(:updated_on) }
    travel_to(2.minutes.from_now) do
      get '/gtt_sync/changes', params: { since: token }, headers: headers
    end

    assert_includes response.parsed_body['issues'].map { |i| i['id'] }, 1
  end
end
