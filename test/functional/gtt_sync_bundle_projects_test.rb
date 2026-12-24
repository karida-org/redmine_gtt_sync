# frozen_string_literal: true

require_relative '../test_helper'

# The project lists of the all-projects bundle. A client offers them as the
# choice of project for a new issue, so a project without issues has to be named,
# and a project the user may not read must never be.
class GttSyncBundleProjectsTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows

  setup do
    Setting.rest_api_enabled = '1'
    @role = Role.find(1)
    @role.update!(permissions: %i[view_issues add_issues use_gtt_sync])
    Role.non_member.update!(permissions: [])
    Member.where(user_id: 2).destroy_all
    Project.all.each { |project| project.disable_module!(:gtt_sync) }
    join(Project.find(1))
    @new = add_project('A new one')
    @headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
  end

  def join(project, role = @role)
    project.enable_module!(:gtt_sync)
    Member.create!(project: project, user_id: 2, roles: [role])
  end

  def add_project(name, role: @role, **attributes)
    project = Project.create!(name: name, identifier: name.parameterize,
                              enabled_module_names: %w[issue_tracking gtt_sync], **attributes)
    Member.create!(project: project, user_id: 2, roles: [role]) if role
    project
  end

  def bundle(path = '/gtt_sync/bundle', headers: @headers)
    get path, headers: headers
    assert_response :success, response.body
    response.parsed_body
  end

  def token(scopes)
    application = Doorkeeper::Application.create!(
      name: 'Bundle test', redirect_uri: 'http://127.0.0.1:7070/', scopes: scopes, confidential: false
    )
    token = Doorkeeper::AccessToken.create!(application: application, resource_owner_id: 2,
                                            scopes: scopes, expires_in: 3600)
    { 'Authorization' => "Bearer #{token.plaintext_token || token.token}" }
  end

  def flags(list)
    list.map { |project| project.values_at('id', 'can_add_issues') }
  end

  test 'a project without issues has a list of its own' do
    assert_equal({ 'id' => @new.id, 'identifier' => 'a-new-one', 'name' => 'A new one',
                   'has_boundary' => false, 'can_add_issues' => true },
                 bundle['projects_without_issues'].sole.except('@id'))
  end

  test 'what released clients read does not change' do
    # QTask takes the only project named in projects and project_boundary as the
    # project of a feature drawn in the field, and the app the first one as its
    # default. A second one would leave such a feature without a project.
    boundary = { type: 'Feature', properties: {}, geometry: {
      type: 'Polygon', coordinates: [[[135, 34], [136, 34], [136, 35], [135, 34]]]
    } }
    @new.update!(geojson: boundary.to_json)

    result = bundle
    assert_equal true, result['projects_without_issues'].sole['has_boundary']
    assert_equal [1], result['projects'].pluck('id')
    assert_equal [], result['project_boundary']['features']
  end

  test 'projects the user could not load are left out' do
    reader = Role.generate!(permissions: %i[use_gtt_sync])
    other = Role.generate!(permissions: %i[view_issues add_issues])
    add_project('Not a member', role: nil)
    add_project('Private', role: nil, is_public: false)
    add_project('No view issues', role: reader)
    add_project('No integration', role: other)
    add_project('No module').disable_module!(:gtt_sync)
    add_project('Closed').close
    add_project('Archived').archive

    assert_equal [@new.id], bundle['projects_without_issues'].pluck('id')
  end

  test 'a project whose issues the user may not see counts as one without' do
    own = Role.generate!(permissions: %i[view_issues use_gtt_sync], issues_visibility: 'own')
    project = add_project('Issues of others', role: own)
    Issue.find(1).dup.tap { |issue| issue.assign_attributes(project: project, author_id: 3) }.save!(validate: false)

    assert_equal [@new.id, project.id], bundle['projects_without_issues'].pluck('id')
  end

  test 'can_add_issues follows the role' do
    readable = add_project('Read only', role: Role.generate!(permissions: %i[view_issues use_gtt_sync]))
    result = bundle
    assert_equal [[1, true]], flags(result['projects'])
    assert_equal [[@new.id, true], [readable.id, false]], flags(result['projects_without_issues'])
  end

  test 'an OAuth token narrows both' do
    base = 'view_project view_issues use_gtt_sync'
    result = bundle(headers: token(base))
    assert_equal [[1, false]], flags(result['projects'])
    assert_equal [[@new.id, false]], flags(result['projects_without_issues'])

    result = bundle(headers: token("#{base} add_issues"))
    assert_equal [[@new.id, true]], flags(result['projects_without_issues'])

    # Without view_project the project's own routes are a 404 to this token.
    result = bundle(headers: token('view_issues use_gtt_sync add_issues'))
    assert_equal [], result['projects_without_issues']
  end

  test 'a saved query names only the projects of its issues' do
    query = IssueQuery.create!(name: 'All', user_id: 2, visibility: Query::VISIBILITY_PUBLIC)
    result = bundle("/gtt_sync/bundle?query_id=#{query.id}")
    assert_equal [[1, true]], flags(result['projects'])
    assert_not result.key?('projects_without_issues')
  end

  test 'the number of queries does not grow with the number of projects' do
    bundle
    few = count_queries { bundle }
    5.times { |n| add_project("Extra #{n}") }
    bundle
    assert_operator count_queries { bundle }, :<=, few
  end

  def count_queries(&)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == 'SCHEMA' }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
    count
  end
end
