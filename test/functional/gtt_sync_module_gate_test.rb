# frozen_string_literal: true

require_relative '../test_helper'

# Publishing a location and the Connect page belong to no single project, but
# use_gtt_sync is a project permission: it counts only through a project that
# has the module enabled (#105).
class GttSyncModuleGateTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules

  setup do
    Setting.rest_api_enabled = '1'
    EnabledModule.where(name: 'gtt_sync').delete_all
    # User 4 (rhill) is a member of no active project here.
    Member.where(user_id: 4).destroy_all
    Role.non_member.add_permission!(:use_gtt_sync)
  end

  def publish(user)
    post '/gtt_sync/users/me/location',
         params: { location: { type: 'Point', coordinates: [135.2, 34.7] } },
         headers: { 'X-Redmine-API-Key' => user.api_key }, as: :json
  end

  test 'a Non member grant alone publishes nothing while no project has the module' do
    publish(User.find(4))

    assert_response :forbidden
    assert_nil User.find(4).geom_updated_on
  end

  test 'a Non member grant counts through a public project with the module' do
    Project.find(1).enable_module!(:gtt_sync)

    publish(User.find(4))

    assert_response :success
    assert_not_nil User.find(4).geom_updated_on
  end

  test 'the module in a private project the user is not in does not count' do
    project = Project.find(2)
    project.update_columns(is_public: false)
    project.enable_module!(:gtt_sync)

    publish(User.find(4))

    assert_response :forbidden
  end

  test 'the Connect page and its menu entry follow the same rule' do
    log_user('rhill', 'foo')

    get '/gtt_sync/connect'
    assert_response :forbidden
    get '/my/account'
    assert_select '#top-menu a[href=?]', '/gtt_sync/connect', count: 0

    Project.find(1).enable_module!(:gtt_sync)

    get '/gtt_sync/connect'
    assert_response :success
    get '/my/account'
    assert_select '#top-menu a[href=?]', '/gtt_sync/connect'
  end

  test 'an administrator reaches the Connect page before any project is set up' do
    log_user('admin', 'admin')

    get '/gtt_sync/connect'

    assert_response :success
  end
end
