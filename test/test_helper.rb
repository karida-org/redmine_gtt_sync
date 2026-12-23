# frozen_string_literal: true

# Load the Redmine test harness. This plugin is tested from inside a Redmine
# checkout that has redmine_gtt and redmine_gtt_sync installed under plugins/.
require File.expand_path('../../../../test/test_helper', __FILE__)

# For tests about the OAuth applications the plugin creates and advertises.
# Applications and plugin settings are not fixtures, so rows left in the test
# database (by a set-up script, or an interrupted run) would otherwise decide
# the result. The changes are rolled back with the test's transaction.
module GttSyncNoOauthApplications
  def self.included(base)
    base.setup do
      Doorkeeper::Application.destroy_all
      Setting.where(name: 'plugin_redmine_gtt_sync').delete_all
      Setting.clear_cache
    end
    base.teardown { Setting.clear_cache }
  end
end
