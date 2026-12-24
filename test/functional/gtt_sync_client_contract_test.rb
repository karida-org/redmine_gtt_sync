# frozen_string_literal: true

require_relative '../test_helper'

# The JSON that released clients read. Clients update later than servers, so a
# key listed here must keep its name and its type. Adding keys is fine: these
# tests ignore keys they do not know. If one fails, the change breaks clients.
class GttSyncClientContractTest < Redmine::IntegrationTest
  include GttSyncNoOauthApplications

  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :journals, :journal_details, :enumerations, :workflows,
           :custom_fields, :custom_fields_trackers, :custom_fields_projects,
           :custom_values, :attachments, :issue_relations, :time_entries,
           :versions, :issue_categories, :repositories, :changesets

  # Leaves of a shape: a class, a pattern for strings, or a list of either for
  # "one of these". A one-element Array means "a filled list of".
  ANY = Object
  FLAG = [true, false].freeze
  ID = Integer
  DATE = /\A\d{4}-\d\d-\d\d\z/
  TIME = /\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(Z|[+-]\d\d:\d\d)\z/
  CURSOR = %r{\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z/\d+\z}
  LIST = Array

  OneOf = Struct.new(:shapes)
  def self.maybe(shape) = OneOf.new([shape, nil])

  NAMED = { 'id' => ID, 'name' => String }.freeze
  REFERENCE = { '@id' => String, 'id' => ID, 'name' => String }.freeze

  SUMMARY = {
    'id' => ID, 'project_id' => ID, 'subject' => String, 'status_id' => ID,
    'tracker_id' => ID, 'priority' => String, 'assigned_to' => maybe(String),
    'assigned_to_id' => maybe(ID), 'category' => maybe(String),
    'fixed_version' => maybe(String), 'start_date' => maybe(DATE),
    'due_date' => maybe(DATE), 'done_ratio' => Integer,
    'estimated_hours' => maybe(Numeric), 'created_on' => TIME,
    'updated_on' => TIME, 'lock_version' => Integer, 'editable' => FLAG,
    'custom_fields' => [
      { 'id' => ID, 'name' => String, 'field_format' => String,
        'multiple' => FLAG, 'value' => maybe(ANY) }
    ]
  }.freeze

  POINT = { 'type' => 'Point', 'coordinates' => [Numeric] }.freeze

  REFERENCES = {
    'assigned_to_id' => [NAMED], 'priority_id' => [NAMED],
    'category_id' => [NAMED], 'fixed_version_id' => [NAMED]
  }.freeze

  DOCUMENT = {
    '@context' => Hash, '@id' => String, '@type' => 'gtt:Issue',
    'identifier' => ID, 'subject' => String, 'description' => String,
    'status' => REFERENCE, 'tracker' => REFERENCE,
    'project' => REFERENCE.merge('identifier' => String),
    'priority' => REFERENCE, 'author' => REFERENCE, 'assigned_to' => REFERENCE,
    'category' => REFERENCE, 'parent' => { '@id' => String, 'id' => ID },
    'fixed_version' => REFERENCE, 'start_date' => DATE, 'due_date' => DATE,
    'closed_on' => TIME,
    'done_ratio' => Integer, 'estimated_hours' => Numeric,
    'is_private' => FLAG, 'geometry' => POINT, 'asWKT' => /\ASRID=4326;POINT/i,
    'lock_version' => Integer, 'created_on' => TIME, 'updated_on' => TIME,
    'journals' => [
      { 'id' => ID, 'user' => REFERENCE, 'created_on' => TIME, 'notes' => String,
        'private_notes' => FLAG, 'notes_editable' => FLAG,
        'details' => [{ 'property' => String, 'name' => String }] }
    ],
    'relations' => [
      { 'type' => 'precedes', 'delay' => 2,
        'issue' => { '@id' => String, 'id' => ID, 'subject' => String } }
    ],
    'changesets' => [
      { 'revision' => String, 'committed_on' => TIME, 'committer' => String,
        'comments' => String }
    ],
    'attachments' => [
      { 'id' => ID, 'filename' => String, 'filesize' => Integer,
        'content_type' => String, 'author' => REFERENCE, 'created_on' => TIME,
        'is_image' => FLAG, 'url' => String, 'thumbnail_url' => String,
        'editable' => FLAG, 'deletable' => FLAG }
    ],
    'custom_fields' => [
      { 'id' => ID, 'name' => String, 'field_format' => String,
        'multiple' => FLAG, 'value' => maybe(ANY), 'possible_values' => LIST,
        'value_options' => LIST, 'writable' => FLAG }
    ],
    'editable' => {
      'fields' => [String], 'can_delete' => FLAG, 'can_add_notes' => FLAG,
      'can_add_attachments' => FLAG, 'can_log_time' => FLAG,
      'status_transitions' => [NAMED], 'references' => REFERENCES
    }
  }.freeze

  TIME_ENTRY = {
    'id' => ID, 'project' => NAMED, 'activity' => NAMED.merge('is_default' => FLAG),
    'hours' => Numeric, 'spent_on' => DATE, 'comments' => String,
    'created_on' => TIME, 'updated_on' => TIME,
    'issue' => { 'id' => ID, 'subject' => String }
  }.freeze

  PLACED = { 'type' => 'FeatureCollection',
             'features' => [{ 'type' => 'Feature', 'id' => ID, 'geometry' => POINT,
                              'properties' => SUMMARY }] }.freeze
  EMPTY = { 'type' => 'FeatureCollection', 'features' => LIST }.freeze

  setup do
    Setting.rest_api_enabled = '1'
    Setting.notified_events = []
    Project.find(1).enable_module!(:gtt_sync)
    Role.find(1).add_permission!(:use_gtt_sync, :view_user_locations)
    @headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
    User.current = User.find(2)
    prepare_issue
  end

  teardown { User.current = nil }

  # One issue with every section of the document filled.
  def prepare_issue
    issue = Issue.find(2)
    issue.changesets << Changeset.first
    # An image only: other files have no thumbnail_url.
    Attachment.where(container_type: 'Issue', container_id: 2).where.not(id: 10).delete_all
    Attachment.find(10).update_columns(container_type: 'Issue', container_id: 2)
    issue.init_journal(User.current, 'A note')
    issue.priority_id = 6
    issue.safe_attributes = {
      'geojson' => { type: 'Feature', properties: {},
                     geometry: { type: 'Point', coordinates: [135.0, 34.0] } }.to_json
    }
    issue.description = 'Changed'
    issue.save!
    # Columns only: a parent and a relation would move the dates of issue 2, and
    # a closing date needs a closed status.
    issue.update_columns(category_id: 1, parent_id: 3, due_date: Date.new(2026, 2, 1),
                         closed_on: 1.day.ago, updated_on: 1.hour.ago)
    IssueRelation.where(issue_from_id: 2).or(IssueRelation.where(issue_to_id: 2)).delete_all
    # Without a journal of its own, so that every entry has text and details.
    IssueRelation.insert!({ issue_from_id: 2, issue_to_id: 1, relation_type: 'precedes', delay: 2 })
    Journal.where(journalized_type: 'Issue', journalized_id: 2)
           .where.not(id: issue.journals.maximum(:id)).delete_all
  end

  def fetch(path)
    get "/gtt_sync/#{path}", headers: @headers
    assert_response :success, response.body
    JSON.parse(response.body)
  end

  # Checks every element of a list, not only the first one.
  def assert_shape(shape, value, path = '$')
    case shape
    when Hash
      assert_kind_of Hash, value, path
      shape.each do |key, inner|
        assert value.key?(key), "#{path}.#{key} is missing"
        assert_shape(inner, value[key], "#{path}.#{key}")
      end
    when FLAG then assert_includes FLAG, value, path
    when Array
      assert_kind_of Array, value, path
      assert_not_empty value, "#{path} is empty, so its contents were not checked"
      value.each_with_index { |item, i| assert_shape(shape.first, item, "#{path}[#{i}]") }
    when OneOf then assert_shape(shape.shapes.first, value, path) unless value.nil?
    when Regexp then assert_match shape, value, path
    when Class then assert_kind_of shape, value, path
    else assert_equal shape, value, path
    end
  end

  test 'issue document' do
    assert_shape DOCUMENT, fetch('issues/2')
    assert_equal 'application/ld+json', response.media_type
  end

  test 'history details: labels for references, a link for long text' do
    details = fetch('issues/2')['journals'].sole['details'].index_by { |d| d['name'] }
    assert_shape({ 'property' => 'attr', 'old_value' => String, 'new_value' => '6',
                   'old_label' => String, 'new_label' => 'High' }, details['priority_id'])
    assert_shape({ 'property' => 'attr', 'diff_url' => %r{/journals/\d+/diff\?detail_id=\d+\z} },
                 details['description'])
  end

  test 'issue batch' do
    assert_shape({ 'issues' => [DOCUMENT] }, fetch('issues?ids=2'))
  end

  test 'the .json address some clients use returns the same document' do
    assert_equal fetch('issues/2'), fetch('issues/2.json')
    assert_equal fetch('issues?ids=2'), fetch('issues.json?ids=2')
  end

  test 'project bundle' do
    shape = {
      'project' => { '@id' => String, 'id' => ID, 'identifier' => String,
                     'name' => String, 'boundary' => self.class.maybe(Hash) },
      'issues' => { 'point' => PLACED, 'line' => EMPTY, 'polygon' => EMPTY,
                    'unplaced' => [SUMMARY] },
      'next_since' => CURSOR
    }
    assert_shape shape, fetch('projects/1/bundle')
    assert_shape shape, fetch('projects/ecookbook/bundle')
  end

  test 'all-projects bundle' do
    Project.find(1).children.first.tap { |child| child.issues.destroy_all }.enable_module!(:gtt_sync)
    project = { '@id' => String, 'id' => ID, 'identifier' => String, 'name' => String,
                'has_boundary' => FLAG, 'can_add_issues' => FLAG }
    assert_shape({ 'issues' => { 'point' => PLACED, 'line' => EMPTY,
                                 'polygon' => EMPTY, 'unplaced' => [SUMMARY] },
                   'projects' => [project], 'projects_without_issues' => [project],
                   'project_boundary' => EMPTY,
                   'next_since' => CURSOR }, fetch('bundle'))
  end

  test 'change feed' do
    feed = fetch('changes?since=2000-01-01T00:00:00Z&known_ids=1')
    assert_shape({ 'issues' => [SUMMARY], 'next_since' => CURSOR, 'more' => FLAG,
                   'known_ids' => [ID] }, feed)
    placed, unplaced = feed['issues'].partition { |issue| issue['id'] == 2 }
    assert_shape POINT, placed.sole['geometry']
    assert(unplaced.none? { |issue| issue.key?('geometry') })
    # A client goes on from the cursor it was given, whatever it looks like.
    fetch("changes?since=#{CGI.escape(feed['next_since'])}")
  end

  test 'the feed and the bundles name the user they were made for' do
    ['changes?since=2000-01-01T00:00:00Z', 'bundle', 'projects/1/bundle'].each do |path|
      assert_equal({ 'id' => 2, 'logged_in' => true }, fetch(path)['user'], path)
    end
  end

  test 'project schema' do
    field = NAMED.merge('field_format' => String, 'required' => FLAG,
                        'multiple' => FLAG, 'possible_values' => LIST)
    schema = fetch('projects/1/schema')
    assert_shape(
      { 'project' => NAMED.merge('identifier' => String, 'can_edit_project' => FLAG),
        'trackers' => [NAMED], 'creatable_trackers' => [NAMED], 'statuses' => [NAMED.merge('is_closed' => FLAG)],
        'custom_fields' => [field.merge('value_options' => LIST, 'tracker_ids' => [ID])],
        'time_entry' => { 'can_log_time' => FLAG,
                          'activities' => [NAMED.merge('is_default' => FLAG)],
                          'custom_fields' => [field], 'writable' => [String] },
        'writable' => [String], 'references' => REFERENCES }, schema
    )
    # Clients take the first tracker and the first status as the defaults.
    assert_equal Project.find(1).trackers.sorted.map(&:id), schema['trackers'].pluck('id')
    assert_equal IssueStatus.sorted.ids, schema['statuses'].pluck('id')
  end

  test 'time entries' do
    assert_shape({ 'time_entries' => [TIME_ENTRY], 'total_count' => Integer,
                   'total_hours' => Numeric, 'limit' => Integer },
                 fetch('time_entries'))
  end

  test 'logging time: a flat body and a nested one' do
    fields = { hours: 1.5, activity_id: 9, spent_on: '2026-01-02', comments: 'Site visit' }
    [fields, { time_entry: fields }].each do |body|
      post '/gtt_sync/issues/2/time_entries',
           params: body.to_json,
           headers: @headers.merge('CONTENT_TYPE' => 'application/json')
      assert_response :created, response.body
      entry = response.parsed_body
      assert_shape TIME_ENTRY, entry
      assert_equal [1.5, '2026-01-02', 'Site visit'],
                   entry.values_at('hours', 'spent_on', 'comments')
    end
  end

  test 'logging time again with the same key returns the first entry' do
    headers = @headers.merge('Idempotency-Key' => SecureRandom.uuid)
    answers = [201, 200].map do |status|
      post '/gtt_sync/issues/2/time_entries', headers: headers, as: :json, params: {
        hours: 1.5, activity_id: 9, spent_on: '2026-01-02', comments: 'Site visit'
      }
      assert_response status, response.body
      response.parsed_body
    end
    assert_shape TIME_ENTRY, answers.first
    assert_equal answers.first, answers.last
    assert_equal true, fetch('capabilities')['capabilities']['time_entry_idempotency_key']
  end

  test 'capabilities' do
    report = fetch('capabilities')
    assert_shape({ 'plugin' => 'redmine_gtt_sync', 'version' => String,
                   'redmine' => { 'version' => String, 'rails' => String },
                   'requires' => { 'redmine_gtt' => FLAG },
                   'capabilities' => Hash,
                   'formatting' => { 'text_formatting' => String, 'markdown' => FLAG },
                   'oauth' => { 'authorize_url' => String, 'token_url' => String,
                                'scopes' => [String] } }, report)
    %w[issue_jsonld issue_documents_batch project_bundle query_bundle change_feed
       schema_introspection time_entries time_entry_create user_location_publish
       user_locations query_scoped_bundle].each do |name|
      assert_equal true, report['capabilities'][name], name
    end
  end

  test 'capabilities with both applications set up' do
    Setting.plugin_redmine_gtt_sync = {
      'oauth_application_uid' => RedmineGttSync::OAuth.ensure_qtask_application.uid,
      'oauth_mobile_application_uid' => RedmineGttSync::OAuth.ensure_mobile_application.uid
    }
    client = { 'client_id' => String, 'redirect_uris' => [String], 'scopes' => [String] }
    oauth = fetch('capabilities')['oauth']
    assert_shape({ 'client_id' => String, 'clients' => { 'desktop' => client, 'mobile' => client } },
                 oauth)
    assert_equal oauth['client_id'], oauth['clients']['desktop']['client_id']
    assert_equal ['georeport://oauth/callback'], oauth['clients']['mobile']['redirect_uris']
  end

  test 'user locations' do
    post '/gtt_sync/users/me/location',
         params: { location: { type: 'Point', coordinates: [135.0, 34.0] } }.to_json,
         headers: @headers.merge('CONTENT_TYPE' => 'application/json')
    assert_response :success
    own = response.parsed_body
    assert_includes fetch('projects/1/user_locations')['locations'], own
    assert_shape({ 'user' => NAMED, 'location' => POINT, 'last_heard' => TIME }, own)
  end
end
