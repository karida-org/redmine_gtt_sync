# frozen_string_literal: true

require_relative '../test_helper'

# An answer never holds more than Redmine itself shows the same user.
class GttSyncVisibilityTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows, :time_entries, :custom_fields,
           :custom_fields_trackers, :custom_fields_projects

  setup do
    Setting.rest_api_enabled = '1'
    Project.find(1).enable_module!(:gtt_sync)
    Role.find(1).add_permission!(:use_gtt_sync, :view_changesets, :view_time_entries)
    @headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
  end

  def documents(headers = @headers)
    get '/gtt_sync/issues/1', headers: headers
    assert_response :success
    single = JSON.parse(response.body)
    get '/gtt_sync/issues?ids=1', headers: headers
    [single, response.parsed_body['issues'].sole]
  end

  def commit_on_issue(project, revision, issue = Issue.find(1))
    project.enable_module!(:repository)
    repository = Repository::Subversion.create!(
      project: project, url: "file:///#{revision}", identifier: revision
    )
    changeset = Changeset.create!(
      repository: repository, revision: revision, committer: 'dev',
      committed_on: Time.current, comments: "Commit #{revision}"
    )
    issue.changesets << changeset
  end

  # Redmine can link commits across projects, so the project that decides is
  # the one the repository belongs to.
  test 'a commit is shown only to a user who may see its repository' do
    hidden = Project.generate!(is_public: false)
    commit_on_issue(Project.find(1), 'ours')
    commit_on_issue(hidden, 'theirs')

    documents.each { |doc| assert_equal %w[ours], doc['changesets'].pluck('revision') }

    User.add_to_project(User.find(2), hidden, Role.find(1))
    documents.each do |doc|
      assert_equal %w[ours theirs], doc['changesets'].pluck('revision').sort
    end
  end

  test 'the repositories of a batch are loaded together' do
    counts = [[1, 2], [1, 2, 3, 7, 8]].map do |ids|
      ids.each { |id| commit_on_issue(Project.find(1), "r#{ids.size}-#{id}", Issue.find(id)) }
      loads = 0
      counter = ->(*, payload) { loads += 1 if payload[:sql].include?('FROM "repositories"') }
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') do
        get '/gtt_sync/issues', params: { ids: ids.join(',') }, headers: @headers
      end
      assert(response.parsed_body['issues'].all? { |doc| doc['changesets'].any? })
      loads
    end
    assert_equal counts.first, counts.last
  end

  test 'a history entry with nothing to show is left out' do
    field = IssueCustomField.create!(
      name: 'Internal', field_format: 'string', visible: false, is_for_all: true,
      tracker_ids: [1], role_ids: [2]
    )
    detail = lambda do |journal|
      journal.details.create!(property: 'cf', prop_key: field.id.to_s, value: 'x')
      journal.id
    end
    Issue.find(1).journals.destroy_all # rows other suites left behind
    hidden = detail.call(Journal.create!(journalized: Issue.find(1), user_id: 3))
    noted = detail.call(Journal.create!(journalized: Issue.find(1), user_id: 3, notes: 'Hello'))

    documents.each { |doc| assert_equal [noted], doc['journals'].pluck('id') }

    admin = { 'X-Redmine-API-Key' => User.find(1).api_key }
    documents(admin).each { |doc| assert_equal [hidden, noted], doc['journals'].pluck('id') }
  end

  # Redmine 6.1.6 and 7.0.3 and later leave the entries out themselves; the 403
  # is this plugin's on every version, so the test does not depend on the host.
  test 'a token without view_time_entries is refused' do
    Project.find(1).enable_module!(:time_tracking)
    %w[/gtt_sync/time_entries /gtt_sync/time_entries?project_id=1].each do |path|
      get path, headers: token_with(%i[view_project use_gtt_sync view_issues])
      assert_response :forbidden, "#{path} #{response.body}"

      get path, headers: token_with(%i[view_project use_gtt_sync view_issues view_time_entries])
      assert_operator response.parsed_body['total_count'], :>, 0, path
    end
  end

  def token_with(scopes)
    application = Doorkeeper::Application.create!(
      name: 'Visibility test', redirect_uri: 'http://127.0.0.1:7070/',
      scopes: scopes.join(' '), confidential: false
    )
    token = Doorkeeper::AccessToken.create!(
      application: application, resource_owner_id: 2,
      scopes: scopes.join(' '), expires_in: 3600
    )
    { 'Authorization' => "Bearer #{token.plaintext_token || token.token}" }
  end
end
