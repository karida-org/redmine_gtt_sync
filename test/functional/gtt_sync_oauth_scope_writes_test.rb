# frozen_string_literal: true

require_relative '../test_helper'

# Writes that clients send to Redmine's own API with a token that carries the
# scopes this plugin asks for. A missing scope makes such a write fail although
# the role allows it.
class GttSyncOauthScopeWritesTest < Redmine::IntegrationTest
  include GttSyncNoOauthApplications

  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows, :issue_relations

  setup do
    Setting.rest_api_enabled = '1'
    Setting.notified_events = []
    Project.find(1).enable_module!(:gtt_sync)
    @own = Issue.find(1)
    @own.update_columns(author_id: 2)
    @other = Issue.find(3)
    @other.update_columns(author_id: 3)
    IssueRelation.delete_all
  end

  def role_with(*permissions)
    Role.find(1).update!(permissions: %i[view_issues use_gtt_sync] + permissions)
  end

  def token(scopes = RedmineGttSync::OAuth::SCOPES)
    application = RedmineGttSync::OAuth.ensure_qtask_application
    token = Doorkeeper::AccessToken.create!(application: application, resource_owner_id: 2,
                                            scopes: scopes.join(' '), expires_in: 3600)
    { 'Authorization' => "Bearer #{token.plaintext_token || token.token}" }
  end

  def rename(issue, headers)
    put "/issues/#{issue.id}.json", headers: headers, as: :json,
                                    params: { issue: { subject: 'Renamed' } }
    issue.reload.subject == 'Renamed'
  end

  def relate(headers)
    post "/issues/#{@own.id}/relations.json",
         headers: headers, as: :json,
         params: { relation: { issue_to_id: @other.id, relation_type: 'relates' } }
    response.status
  end

  test 'a role that may edit only its own issues can do so' do
    role_with(:edit_own_issues)
    headers = token

    get '/gtt_sync/issues/1', headers: headers
    assert_includes JSON.parse(response.body)['editable']['fields'], 'subject'
    assert rename(@own, headers)
    assert_not rename(@other, headers)
  end

  test 'a role that may manage relations can create one' do
    role_with(:manage_issue_relations)
    assert_equal 201, relate(token)
  end

  test 'the scopes give nothing that the role does not allow' do
    role_with
    headers = token
    assert_not rename(@own, headers)
    assert_equal 403, relate(headers)
  end

  test 'a token from before the scopes were added works as it did' do
    role_with(:edit_own_issues, :manage_issue_relations)
    headers = token(RedmineGttSync::OAuth::SCOPES - %w[edit_own_issues manage_issue_relations])

    get '/gtt_sync/changes?since=2000-01-01T00:00:00Z&known_ids=1', headers: headers
    assert_response :success
    assert_includes response.parsed_body['known_ids'], 1
    assert_not rename(@own, headers)
    assert_equal 403, relate(headers)
  end

  test 'an application from before the scopes advertises what it can grant' do
    old = RedmineGttSync::OAuth::SCOPES - %w[edit_own_issues manage_issue_relations]
    application = RedmineGttSync::OAuth.ensure_mobile_application
    application.update!(scopes: old.join(' '))
    Setting.plugin_redmine_gtt_sync = { 'oauth_mobile_application_uid' => application.uid }

    get '/gtt_sync/capabilities'
    assert_equal old, response.parsed_body['oauth']['clients']['mobile']['scopes']
  end
end
