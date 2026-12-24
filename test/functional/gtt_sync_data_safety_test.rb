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

  test 'a request that lost its credentials is a 401, never an empty answer' do
    # Nobody granted the integration to anonymous users. A proxy that drops the
    # Authorization header, or a client with an empty key, ends up here.
    [{}, { 'X-Redmine-API-Key' => '' }].each do |headers|
      [FEED, '/gtt_sync/bundle', '/gtt_sync/issues?ids=1',
       '/gtt_sync/time_entries'].each do |path|
        get path, headers: headers
        assert_response :unauthorized, "#{headers} #{path}"
      end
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
      (PROTECTED - ['/gtt_sync/projects/ecookbook/user_locations']).each do |path|
        get path, headers: headers
        assert_response :forbidden, "#{scopes} #{path}"
        assert_match(/scope/, response.parsed_body['error'])
      end
    end
  end

  test 'a token without use_gtt_sync cannot use the location endpoints' do
    headers = token_with(%i[view_project view_issues view_user_locations])
    get '/gtt_sync/projects/ecookbook/user_locations', headers: headers
    assert_response :forbidden

    post '/gtt_sync/users/me/location', headers: headers, as: :json,
                                        params: { location: { type: 'Point', coordinates: [1, 2] } }
    assert_response :forbidden
    assert_nil User.find(2).geom_updated_on
  end

  test 'a token in the address that is not accepted is a 401' do
    Role.anonymous.add_permission!(:use_gtt_sync)
    %w[key access_token bearer_token].each do |name|
      get "#{FEED}&#{name}=nope"
      assert_response :unauthorized, name
    end
  end

  test 'view_issues in some other project does not make an empty answer' do
    # User 2 has the integration in project 1 without view_issues there, and
    # may read issues in public projects that do not have the integration.
    Member.where(user_id: 2).where.not(project_id: 1).destroy_all
    Role.find(1).remove_permission!(:view_issues)
    assert Role.non_member.has_permission?(:view_issues)
    Project.where.not(id: 1).each { |project| project.disable_module!(:gtt_sync) }

    get FEED, headers: { 'X-Redmine-API-Key' => User.find(2).api_key }
    assert_response :forbidden
  end

  test 'a role from the Non member group counts for members of other projects' do
    # User 2's own role allows nothing; public project 1 opens the integration
    # to everyone who is not a member of it.
    Member.where(user_id: 2, project_id: 1).destroy_all
    Role.find(1).update!(permissions: [])
    Role.non_member.update!(permissions: [])
    role = Role.generate!(permissions: %i[view_issues use_gtt_sync])
    Member.create!(project_id: 1, principal: Group.non_member, roles: [role])
    assert User.find(2).memberships.any?

    get FEED, headers: { 'X-Redmine-API-Key' => User.find(2).api_key }

    assert_response :success
    assert_includes response.parsed_body['known_ids'], 1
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

  test 'an answer to the anonymous user can be told from one to a signed-in user' do
    # With the integration open to the public, a request that loses its
    # credentials is not an error, and its known_ids is the shorter public list.
    Role.anonymous.add_permission!(:use_gtt_sync)
    Issue.find(1).update_columns(is_private: true, author_id: 2)
    key = { 'X-Redmine-API-Key' => User.find(2).api_key }

    [FEED, '/gtt_sync/bundle', '/gtt_sync/projects/ecookbook/bundle'].each do |path|
      get path, headers: key
      assert_equal({ 'id' => 2, 'logged_in' => true }, response.parsed_body['user'], path)

      get path
      assert_response :success, path
      assert_equal({ 'id' => User.anonymous.id, 'logged_in' => false },
                   response.parsed_body['user'], path)
    end

    get FEED, headers: key
    assert_includes response.parsed_body['known_ids'], 1
    get FEED
    assert_not_includes response.parsed_body['known_ids'], 1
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

  test 'a client that starts from its own clock gets what it could not know of' do
    headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
    # Changed after the bundle was read; the device clock is 5 minutes fast.
    Issue.find(1).update_column(:updated_on, 20.seconds.ago)
    [5.minutes, 3.hours].each do |ahead|
      get '/gtt_sync/changes', headers: headers, params: { since: ahead.from_now.utc.iso8601 }
      assert_includes response.parsed_body['issues'].pluck('id'), 1, ahead.inspect
    end

    # Stamped before the bundle, but committed after it; the clock is right.
    Issue.find(1).update_column(:updated_on, 10.minutes.ago)
    get '/gtt_sync/changes', headers: headers, params: { since: 1.minute.ago.utc.iso8601 }
    assert_includes response.parsed_body['issues'].pluck('id'), 1

    # Only the first request starts earlier. The token goes on from there.
    get '/gtt_sync/changes', headers: headers, params: { since: response.parsed_body['next_since'] }
    assert_equal [], response.parsed_body['issues']
  end

  test 'a token past the horizon moves back to it' do
    headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
    get '/gtt_sync/changes', headers: headers, params: {
      since: "#{1.day.from_now.utc.iso8601(6)}/5"
    }
    assert_operator Time.iso8601(response.parsed_body['next_since'].split('/').first), :<, Time.current
  end

  test 'a first sync from a clock that runs ahead does not skip later changes' do
    headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
    Issue.update_all(updated_on: 1.day.ago)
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
