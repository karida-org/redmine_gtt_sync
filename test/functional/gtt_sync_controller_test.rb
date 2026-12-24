# frozen_string_literal: true

require_relative '../test_helper'
require_relative '../../app/controllers/gtt_sync_controller'

# End-to-end coverage of the controller: id-vs-identifier resolution, the 404
# (visibility) path, and the governance gate (gtt_sync module + use_gtt_sync).
class GttSyncControllerTest < ActionController::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :issue_statuses, :issues,
           :journals, :journal_details

  setup do
    # Governance opt-in: enable the module on project 1 so access is allowed
    # for a permitted user (admin holds every permission). Tests that assert the
    # gate itself override this.
    project = Project.find(1)
    project.enabled_module_names = project.enabled_module_names | ['gtt_sync']
  end

  def issue_count(json)
    geometry = %w[point line polygon].sum do |kind|
      json['issues'][kind]['features'].size
    end
    geometry + json['issues']['unplaced'].size
  end

  # All issue ids in a bundle, spatial and unplaced alike.
  def issue_ids(json)
    spatial = %w[point line polygon].flat_map do |kind|
      json['issues'][kind]['features'].map { |feature| feature['id'] }
    end
    spatial + json['issues']['unplaced'].map { |issue| issue['id'] }
  end

  test 'resolves a project by identifier' do
    @request.session[:user_id] = 1
    get :project_bundle, params: { id: 'ecookbook' }
    assert_response :success
    body = JSON.parse(response.body)
    assert_equal 'ecookbook', body['project']['identifier']
    assert body['issues'].key?('unplaced')
  end

  test 'resolves a project by numeric id' do
    @request.session[:user_id] = 1
    get :project_bundle, params: { id: '1' }
    assert_response :success
    assert_equal 1, JSON.parse(response.body)['project']['id']
  end

  test 'unknown project returns 404' do
    @request.session[:user_id] = 1
    get :project_bundle, params: { id: 'no-such-project' }
    assert_response :not_found
  end

  test 'project_bundle applies an optional query filter within the project' do
    @request.session[:user_id] = 1
    get :project_bundle, params: { id: 'ecookbook' }
    assert_operator issue_count(JSON.parse(response.body)), :>, 0

    # A query whose filter matches nothing, run in the project's context, must
    # narrow the bundle to zero - proving the query_id is actually applied.
    query = IssueQuery.new(
      name: 'no match', user: User.find(1), visibility: Query::VISIBILITY_PUBLIC
    )
    query.add_filter('subject', '~', ['zzz-no-such-subject-zzz'])
    query.save!
    get :project_bundle, params: { id: 'ecookbook', query_id: query.id }
    assert_response :success
    assert_equal 0, issue_count(JSON.parse(response.body))
  end

  test 'project_bundle query path gates subproject issues on the integration' do
    # A project-scoped query spans the subtree when display_subprojects_issues
    # is on (the Redmine default). Issue 5 lives in project 3, a subproject of
    # eCookbook that never enabled the gtt_sync module, so it must not ride in
    # through its parent's bundle.
    @request.session[:user_id] = 1
    query = IssueQuery.create!(
      name: 'match all', user: User.find(1), visibility: Query::VISIBILITY_PUBLIC
    )
    with_settings display_subprojects_issues: '1' do
      get :project_bundle, params: { id: 'ecookbook', query_id: query.id }
      assert_response :success
      ids = issue_ids(JSON.parse(response.body))
      assert_includes ids, 1, 'parent-project issue expected'
      assert_not_includes ids, 5, 'subproject without the module must be gated'

      # Once the subproject opts in, its issues are included again.
      subproject = Project.find(3)
      subproject.enabled_module_names = subproject.enabled_module_names | ['gtt_sync']
      get :project_bundle, params: { id: 'ecookbook', query_id: query.id }
      assert_includes issue_ids(JSON.parse(response.body)), 5
    end
  end

  test 'project_bundle with an unknown query is 404' do
    @request.session[:user_id] = 1
    get :project_bundle, params: { id: 'ecookbook', query_id: 999_999 }
    assert_response :not_found
  end

  test 'project the user cannot see returns 404 (visibility is enforced)' do
    # Private project; an anonymous request must not see it (login not required
    # so it is the visibility 404, not a login redirect).
    Project.find(1).update_column(:is_public, false)
    with_settings login_required: '0' do
      get :project_bundle, params: { id: 'ecookbook' }
    end
    assert_response :not_found
  end

  test 'forbidden when the gtt_sync module is disabled' do
    project = Project.find(1)
    project.enabled_module_names = project.enabled_module_names - ['gtt_sync']
    @request.session[:user_id] = 1
    get :project_bundle, params: { id: 'ecookbook' }
    assert_response :forbidden
  end

  test 'forbidden when the user role lacks use_gtt_sync' do
    # jsmith (member of ecookbook) can see the project and its issues, but no
    # role has the new use_gtt_sync permission, so integration access is denied
    # even with the module enabled.
    @request.session[:user_id] = 2
    get :project_bundle, params: { id: 'ecookbook' }
    assert_response :forbidden
  end

  test 'schema exposes trackers, statuses, custom fields, and writable fields' do
    field = IssueCustomField.create!(
      name: 'Severity', field_format: 'list',
      possible_values: %w[Low Medium High], is_for_all: true
    )
    field.trackers = Tracker.all

    @request.session[:user_id] = 1
    get :project_schema, params: { id: 'ecookbook' }
    assert_response :success
    body = JSON.parse(response.body)
    assert body['trackers'].any?
    assert body['statuses'].any?
    assert_includes body['writable'], 'subject'
    assert_includes body['writable'], 'geojson'
    assert(body['custom_fields'].any? { |cf| cf['name'] == 'Severity' })
    # The project block carries the boundary-write affordance (#75); admin may.
    assert_equal true, body['project']['can_edit_project']
  end

  test 'schema returns 404 for an unknown project' do
    @request.session[:user_id] = 1
    get :project_schema, params: { id: 'no-such-project' }
    assert_response :not_found
  end

  test 'schema is forbidden without integration access' do
    project = Project.find(1)
    project.enabled_module_names = project.enabled_module_names - ['gtt_sync']
    @request.session[:user_id] = 1
    get :project_schema, params: { id: 'ecookbook' }
    assert_response :forbidden
  end

  test 'issue document carries the rich sections' do
    @request.session[:user_id] = 1
    get :issue, params: { id: 1 }
    assert_response :success
    doc = JSON.parse(response.body)
    # The canonical data model always exposes these sections (possibly empty).
    assert doc.key?('journals')
    assert doc.key?('relations')
    assert doc.key?('changesets')
    assert doc.key?('attachments')
    assert doc.key?('custom_fields')
    # RBAC editing contract: writable fields + valid status transitions.
    assert_includes doc['editable']['fields'], 'subject'
    assert_includes doc['editable']['fields'], 'status_id'
    assert doc['editable']['status_transitions'].any?
    # Issue 1 has journals in the fixtures, with change details.
    assert doc['journals'].any?, 'expected journals from fixtures'
    assert(doc['journals'].any? { |j| j['details'].any? })
  end

  test 'batch issue documents returns single-issue-shaped docs in one response' do
    @request.session[:user_id] = 1
    get :issue_documents, params: { ids: '1,2,3' }
    assert_response :success
    docs = JSON.parse(response.body)['issues']
    assert_equal [1, 2, 3], docs.map { |d| d['identifier'] }.sort
    # Each entry carries the same canonical sections as the single-issue
    # endpoint, so a client can reuse one parser for both.
    docs.each do |doc|
      assert doc.key?('@id')
      assert doc.key?('journals')
      assert doc.key?('editable')
      assert doc.key?('lock_version')
    end
    # Issue 1 has journals in the fixtures - the rich sections really render.
    assert(docs.find { |d| d['identifier'] == 1 }['journals'].any?)
  end

  test 'batch omits issues outside integration-enabled projects' do
    # Issue 4 is in project 2, which never got the gtt_sync module in setup:
    # it is silently omitted (the batch counterpart of the single-issue gate),
    # not an error that fails the whole request.
    @request.session[:user_id] = 1
    get :issue_documents, params: { ids: '1,4' }
    assert_response :success
    identifiers = JSON.parse(response.body)['issues'].map { |d| d['identifier'] }
    assert_equal [1], identifiers
  end

  test 'batch omits unknown ids without failing the request' do
    @request.session[:user_id] = 1
    get :issue_documents, params: { ids: '1,999999' }
    assert_response :success
    identifiers = JSON.parse(response.body)['issues'].map { |d| d['identifier'] }
    assert_equal [1], identifiers
  end

  test 'batch with malformed ids is a bad request' do
    # Malformed input is rejected outright - silently dropping a bad token
    # would let a broken client read `ids=1,abc` as a clean answer for 1.
    @request.session[:user_id] = 1
    get :issue_documents, params: { ids: '' }
    assert_response :bad_request
    get :issue_documents, params: { ids: 'abc,,-' }
    assert_response :bad_request
    get :issue_documents, params: { ids: '1,abc' }
    assert_response :bad_request
    get :issue_documents, params: { ids: '1,-2' }
    assert_response :bad_request
  end

  test 'batch enforces the per-request id cap' do
    @request.session[:user_id] = 1
    too_many = (1..(GttSyncController::ISSUE_DOCUMENTS_LIMIT + 1)).to_a.join(',')
    get :issue_documents, params: { ids: too_many }
    assert_response :bad_request
    # The cap counts raw tokens, so duplicates can't smuggle an oversized
    # request past a post-dedup size check.
    repeats = Array.new(GttSyncController::ISSUE_DOCUMENTS_LIMIT + 1, '1').join(',')
    get :issue_documents, params: { ids: repeats }
    assert_response :bad_request
  end

  test 'issue is forbidden without integration access' do
    # Issue 1 is in project 1; the user can view it, but with the module
    # disabled the integration gate returns 403.
    project = Project.find(1)
    project.enabled_module_names = project.enabled_module_names - ['gtt_sync']
    @request.session[:user_id] = 1
    get :issue, params: { id: 1 }
    assert_response :forbidden
  end

  test 'journals arrive oldest first, also after an old note was edited' do
    @request.session[:user_id] = 1
    notes = Array.new(3) do |n|
      Journal.create!(journalized: Issue.find(1), user: User.find(1),
                      notes: "note #{n}", created_on: n.hours.ago)
    end
    # PostgreSQL writes an updated row to a new place in the table, so without
    # an ORDER BY it comes back last.
    notes.each { |note| note.update_columns(notes: "#{note.notes} edited") }
    expected = Issue.find(1).journals.reorder(:created_on, :id).ids

    get :issue, params: { id: 1 }
    document = JSON.parse(response.body)
    assert_equal(expected, document['journals'].map { |j| j['id'] })

    get :issue_documents, params: { ids: '1' }
    document = JSON.parse(response.body)['issues'].sole
    assert_equal(expected, document['journals'].map { |j| j['id'] })
  end
end
