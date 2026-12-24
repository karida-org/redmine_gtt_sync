# frozen_string_literal: true

require_relative '../test_helper'

# creatable_trackers in the project schema: what this user may file a new issue
# with. Compared with what Redmine does on a create, not only with its lists.
class GttSyncCreatableTrackersTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows

  setup do
    Setting.rest_api_enabled = '1'
    Setting.notified_events = []
    Project.find(1).enable_module!(:gtt_sync)
    @role = Role.find(1)
    @role.update!(permissions: %i[view_issues add_issues use_gtt_sync])
    @headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
  end

  def allow_trackers(*ids)
    @role.set_permission_trackers(:add_issues, ids)
    @role.save!
  end

  def schema(headers = @headers)
    get '/gtt_sync/projects/1/schema', headers: headers
    assert_response :success, response.body
    response.parsed_body
  end

  def create_with(tracker_id)
    post '/issues.json', headers: @headers, as: :json, params: {
      issue: { project_id: 1, tracker_id: tracker_id, subject: 'New', priority_id: 5 }
    }
    response.parsed_body.dig('issue', 'tracker', 'id')
  end

  test 'a role that may use every tracker gets the full list' do
    result = schema
    assert_equal result['trackers'], result['creatable_trackers']
  end

  test 'a role limited to one tracker gets that one, and trackers stays complete' do
    allow_trackers(3)
    result = schema

    assert_equal([{ 'id' => 3, 'name' => 'Support request' }], result['creatable_trackers'])
    assert_equal [1, 2, 3], result['trackers'].pluck('id')
    assert_equal 3, create_with(3)
    # Why the key exists: depending on its version, Redmine refuses the first
    # tracker or files the issue with another one.
    assert_includes [nil, 3], create_with(1)
  end

  test 'nothing without the permission to add issues' do
    @role.remove_permission!(:add_issues)
    assert_equal [], schema['creatable_trackers']
  end

  test 'nothing in a project without the issue tracking module' do
    # Such a project also lacks view_issues, so the route itself refuses it.
    project = Project.find(1)
    project.disable_module!(:issue_tracking)
    assert_equal [], RedmineGttSync::ProjectSchema.creatable_trackers(project.reload, User.find(2))
  end

  test 'nothing for an OAuth token without the add_issues scope' do
    scopes = 'view_project view_issues use_gtt_sync'
    application = Doorkeeper::Application.create!(
      name: 'Tracker test', redirect_uri: 'http://127.0.0.1:7070/',
      scopes: "#{scopes} add_issues", confidential: false
    )
    { scopes => [], "#{scopes} add_issues" => [1, 2, 3] }.each do |granted, expected|
      token = Doorkeeper::AccessToken.create!(application: application, resource_owner_id: 2,
                                              scopes: granted, expires_in: 3600)
      result = schema('Authorization' => "Bearer #{token.plaintext_token || token.token}")
      assert_equal expected, result['creatable_trackers'].pluck('id'), granted
    end
  end
end
