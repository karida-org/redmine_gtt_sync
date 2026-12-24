# frozen_string_literal: true

require_relative '../test_helper'

# The number of database queries must not grow with the number of issues.
class GttSyncQueryCountTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :issues, :enumerations, :workflows, :custom_fields,
           :custom_fields_trackers, :custom_fields_projects

  setup do
    Setting.rest_api_enabled = '1'
    Setting.notified_events = []
    Project.find(1).enable_module!(:gtt_sync)
    Role.find(1).add_permission!(:use_gtt_sync)
    @headers = { 'X-Redmine-API-Key' => User.find(2).api_key }
  end

  def add_issues(count)
    target = Issue.find(1)
    Array.new(count) do |n|
      issue = Issue.create!(project_id: 1, tracker_id: 1 + (n % 3), author_id: 1 + (n % 3),
                            subject: "Count #{n}", status_id: 1,
                            priority: IssuePriority.first)
      IssueRelation.create!(issue_from: issue, issue_to: target, relation_type: 'relates')
      journal = Journal.create!(journalized: issue, user_id: 2, notes: 'A note')
      journal.details.create!(property: 'cf', prop_key: '2', old_value: 'a', value: 'b')
      TimeEntry.create!(project_id: 1, issue: issue, user_id: 2, author_id: 2, hours: 1,
                        spent_on: Date.new(2026, 1, 1),
                        activity: TimeEntryActivity.active.first)
      issue.update_column(:updated_on, 1.day.ago)
      issue.id
    end
  end

  # Repeated queries answered from Rails' query cache count too, since each one
  # still costs time. The list of custom fields is left out: Redmine itself looks
  # it up once per time entry, and that list is capped at 200.
  IGNORED = ['SCHEMA', 'CustomField Load'].freeze

  def queries_for(path, ignored: ['SCHEMA'])
    get path, headers: @headers # the first request also fills Redmine's caches
    count = 0
    counter = ->(*, payload) { count += 1 unless ignored.include?(payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') do
      get path, headers: @headers
    end
    assert_response :success, path
    count
  end

  {
    'project bundle' => ->(_) { '/gtt_sync/projects/1/bundle' },
    'all-projects bundle' => ->(_) { '/gtt_sync/bundle' },
    'change feed' => ->(_) { '/gtt_sync/changes?since=2000-01-01T00:00:00Z' },
    'time entries' => ->(_) { '/gtt_sync/time_entries' }
  }.each do |name, path|
    test "#{name}: queries do not grow with the number of issues" do
      ignored = name == 'time entries' ? IGNORED : ['SCHEMA']
      few = queries_for(path.call(add_issues(3)), ignored: ignored)
      many = queries_for(path.call(add_issues(9)), ignored: ignored)
      assert_operator many, :<=, few, name
    end
  end

  # Redmine works out the editing rules of each issue on its own, so the total
  # does grow; the parts of the document must not add to it.
  LOADED_TOGETHER = %w[issue_relations journals journal_details changesets
                       attachments custom_fields].freeze

  test 'issue batch: the parts of the documents are loaded together' do
    counts = [3, 9].map do |size|
      ids = add_issues(size)
      statements = []
      collector = ->(*, payload) { statements << payload[:sql] }
      ActiveSupport::Notifications.subscribed(collector, 'sql.active_record') do
        get '/gtt_sync/issues', params: { ids: ids.join(',') }, headers: @headers
      end
      documents = response.parsed_body['issues']
      assert(documents.all? { |doc| doc['relations'].sole['issue']['id'] == 1 })
      LOADED_TOGETHER.index_with { |table| statements.count { |sql| sql.include?(%(FROM "#{table}")) } }
    end
    assert_equal counts.first, counts.last
  end
end
