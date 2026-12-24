# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class RedmineGttSyncOAuthTest < ActiveSupport::TestCase
  include GttSyncNoOauthApplications

  def test_zeitwerk_resolves_oauth_rb_to_the_acronym_constant
    # Redmine's plugin loader adds plugin lib/ as an eager load path, so Zeitwerk
    # derives this module's name from the filename. Without the inflection
    # registered in init.rb it expects Oauth, and a production instance (which
    # eager loads, unlike test) dies at boot with a NameError (#81). Pinned here
    # so removing that line fails a test, not only the CI eager-load gate.
    inflector = Rails.autoloaders.main.inflector
    assert_equal 'OAuth', inflector.camelize('oauth', 'lib/redmine_gtt_sync/oauth.rb')
    # Scoped to this exact basename: neighbouring oauth_* files keep the
    # camelization Zeitwerk derives by default.
    assert_equal 'OauthClient', inflector.camelize('oauth_client', 'x/oauth_client.rb')
    assert_equal 'OauthProvider', inflector.camelize('oauth_provider', 'x/oauth_provider.rb')
  end

  def test_scopes_cover_the_project_boundary_write
    # The boundary write is PUT /projects/:id.json (redmine_gtt geojson
    # safe-attribute), gated by edit_project. Without the scope a boundary save
    # is refused over OAuth even for a user who may edit the project (#75).
    assert_includes RedmineGttSync::OAuth::SCOPES, 'edit_project'
  end

  def test_every_scope_is_a_real_redmine_permission
    # Doorkeeper scopes = AccessControl.permissions: a scope that maps to no
    # permission would never be grantable. Guards typos in the list.
    permissions = Redmine::AccessControl.permissions.map { |p| p.name.to_s }
    RedmineGttSync::OAuth::SCOPES.each do |scope|
      assert_includes permissions, scope, "#{scope} is not a Redmine permission"
    end
  end

  def test_advertisement_includes_client_id_only_when_given
    base = 'https://demo.example.org'
    without = RedmineGttSync::OAuth.advertisement(base)
    with = RedmineGttSync::OAuth.advertisement(base, client_id: 'abc')
    refute without.key?(:client_id)
    assert_equal 'abc', with[:client_id]
    # A blank client_id is treated as absent.
    assert_not RedmineGttSync::OAuth.advertisement(base, client_id: '').key?(:client_id)
  end

  # The list that clients of an application registered by hand sign in with. It
  # must not grow: such an application lacks a new scope, and asking for it makes
  # Redmine refuse the sign-in.
  SCOPES_OF_0_6 = %w[
    view_project search_project edit_project view_issues add_issues edit_issues
    delete_issues set_issues_private add_issue_notes edit_issue_notes
    edit_own_issue_notes view_private_notes set_notes_private view_time_entries
    log_time view_gtt_settings use_gtt_sync view_user_locations
  ].freeze

  def test_advertisement_keeps_the_old_scopes_without_a_resolvable_app
    base = 'https://demo.example.org'
    # No app advertised, and a client_id that resolves to no public app.
    assert_equal(SCOPES_OF_0_6, RedmineGttSync::OAuth.advertisement(base)[:scopes])
    assert_equal(SCOPES_OF_0_6,
                 RedmineGttSync::OAuth.advertisement(base, client_id: 'nope')[:scopes])
  end

  def test_advertisement_uses_the_apps_own_scopes_when_advertised
    # The app's allowlist is the source of truth: advertise the intersection of
    # what QTask uses and what the app permits, so the client requests exactly
    # what Doorkeeper will grant (no invalid_scope), and a narrowed app just
    # drops the corresponding scopes.
    narrowed = RedmineGttSync::OAuth::SCOPES - %w[delete_issues edit_own_issue_notes]
    app = Doorkeeper::Application.create!(
      name: 'QTask narrowed', redirect_uri: 'http://127.0.0.1:7070/',
      scopes: narrowed.join(' '), confidential: false
    )
    advertised = RedmineGttSync::OAuth.advertisement(
      'https://demo.example.org', client_id: app.uid
    )[:scopes]
    assert_equal narrowed, advertised
    assert_not_includes advertised, 'delete_issues'
    # Advertised scopes never exceed what the app permits.
    assert_empty(advertised - app.scopes.to_a.map(&:to_s))
  end

  def test_advertisement_ignores_app_scopes_outside_the_qtask_set
    # An admin expanding the app with unrelated scopes doesn't bloat the request:
    # only scopes QTask actually uses are advertised.
    app = Doorkeeper::Application.create!(
      name: 'QTask expanded', redirect_uri: 'http://127.0.0.1:7070/',
      scopes: (RedmineGttSync::OAuth::SCOPES + %w[view_calendar]).join(' '),
      confidential: false
    )
    advertised = RedmineGttSync::OAuth.advertisement(
      'https://demo.example.org', client_id: app.uid
    )[:scopes]
    assert_equal RedmineGttSync::OAuth::SCOPES, advertised
    assert_not_includes advertised, 'view_calendar'
  end

  def test_scope_status_splits_granted_and_ungranted_against_the_app
    narrowed = RedmineGttSync::OAuth::SCOPES - %w[delete_issues]
    app = Doorkeeper::Application.create!(
      name: 'QTask status', redirect_uri: 'http://127.0.0.1:7070/',
      scopes: narrowed.join(' '), confidential: false
    )
    status = RedmineGttSync::OAuth.scope_status(app.uid)
    assert_equal narrowed, status[:granted]
    assert_equal %w[delete_issues], status[:ungranted]
    # No app -> the list from before scopes were added, nothing ungranted.
    none = RedmineGttSync::OAuth.scope_status(nil)
    assert_equal SCOPES_OF_0_6, none[:granted]
    assert_empty none[:ungranted]
  end

  def test_qgis_oauth2_config_scopes_follow_the_app
    narrowed = RedmineGttSync::OAuth::SCOPES - %w[delete_issues]
    app = Doorkeeper::Application.create!(
      name: 'QTask cfg', redirect_uri: 'http://127.0.0.1:7070/',
      scopes: narrowed.join(' '), confidential: false
    )
    cfg = RedmineGttSync::OAuth.qgis_oauth2_config('https://demo.example.org', app.uid)
    # The downloadable config must request only what the app grants, or importing
    # it hits invalid_scope for a narrowed app.
    assert_equal narrowed.join(' '), cfg[:scope]
    assert_not_includes cfg[:scope].split, 'delete_issues'
  end

  def test_qgis_oauth2_config_persists_token_and_uses_pkce
    cfg = RedmineGttSync::OAuth.qgis_oauth2_config('https://demo.example.org', 'cid')
    # Persist across restarts (matches QTask's default) so an imported config
    # doesn't re-authorize in the browser every launch.
    assert_equal true, cfg[:persistToken]
    # Authorization Code + PKCE, Bearer header, public client (no secret).
    assert_equal 3, cfg[:grantFlow]
    assert_equal 0, cfg[:accessMethod]
    assert_nil cfg[:clientSecret]
    assert_equal 'cid', cfg[:clientId]
    assert_equal 'https://demo.example.org/oauth/authorize', cfg[:requestUrl]
  end

  def test_ensure_qtask_application_creates_a_public_pkce_app
    app = RedmineGttSync::OAuth.ensure_qtask_application
    assert app.persisted?
    assert_not app.confidential?
    assert_equal RedmineGttSync::OAuth::QTASK_REDIRECT_URI, app.redirect_uri
    assert_equal RedmineGttSync::OAuth::SCOPES.join(' '), app.scopes.to_s
  end

  def test_ensure_qtask_application_is_idempotent_and_reconciles
    first = RedmineGttSync::OAuth.ensure_qtask_application
    # Drift redirect + scopes, then re-run: same record, values restored.
    first.update!(scopes: 'view_issues', redirect_uri: 'http://127.0.0.1:9999/')
    second = RedmineGttSync::OAuth.ensure_qtask_application
    assert_equal first.id, second.id
    assert_equal RedmineGttSync::OAuth::SCOPES.join(' '), second.scopes.to_s
    assert_equal RedmineGttSync::OAuth::QTASK_REDIRECT_URI, second.redirect_uri
  end

  def test_ensure_always_picks_the_same_of_two_apps_with_the_same_name
    # Redmine lets an administrator register the same name twice. Without a
    # fixed order the database may return either one, so a second click could
    # change a different application than the first.
    older, newer = Array.new(2) do
      Doorkeeper::Application.create!(
        name: RedmineGttSync::OAuth::QTASK_APP_NAME, scopes: 'view_issues',
        redirect_uri: 'http://127.0.0.1:7070/', confidential: false
      )
    end
    # An update moves the row, which changes the order PostgreSQL returns.
    older.update!(redirect_uri: 'http://127.0.0.1:9999/')
    2.times { assert_equal older.id, RedmineGttSync::OAuth.ensure_qtask_application.id }
    assert_equal 'view_issues', newer.reload.scopes.to_s

    # The one the settings advertise comes first: clients are signed in with it.
    Setting.plugin_redmine_gtt_sync = { 'oauth_application_uid' => newer.uid }
    assert_equal newer.id, RedmineGttSync::OAuth.ensure_qtask_application.id
  end

  def test_ensure_ignores_a_confidential_app_of_the_same_name
    confidential = Doorkeeper::Application.create!(
      name: RedmineGttSync::OAuth::QTASK_APP_NAME,
      redirect_uri: 'http://127.0.0.1:7070/', scopes: 'view_issues', confidential: true
    )
    app = RedmineGttSync::OAuth.ensure_qtask_application
    assert_not_equal confidential.id, app.id
    assert_not app.confidential?
  end

  def test_ensure_mobile_application_creates_a_public_custom_scheme_app
    app = RedmineGttSync::OAuth.ensure_mobile_application
    assert app.persisted?
    assert_not app.confidential?
    assert_equal RedmineGttSync::OAuth::MOBILE_REDIRECT_URI, app.redirect_uri
    assert_equal RedmineGttSync::OAuth::SCOPES.join(' '), app.scopes.to_s
    # A phone cannot listen on a loopback port, so the redirect is a custom
    # URL scheme, which Doorkeeper must accept as-is.
    assert app.redirect_uri.start_with?('georeport://')
  end

  def test_ensure_mobile_application_is_idempotent_and_reconciles
    first = RedmineGttSync::OAuth.ensure_mobile_application
    first.update!(scopes: 'view_issues', redirect_uri: 'georeport://drifted')
    second = RedmineGttSync::OAuth.ensure_mobile_application
    assert_equal first.id, second.id
    assert_equal RedmineGttSync::OAuth::SCOPES.join(' '), second.scopes.to_s
    assert_equal RedmineGttSync::OAuth::MOBILE_REDIRECT_URI, second.redirect_uri
  end

  def test_advertisement_has_no_clients_block_when_nothing_is_advertised
    ad = RedmineGttSync::OAuth.advertisement('https://demo.example.org')
    assert_not ad.key?(:clients)
  end

  def test_advertisement_clients_carry_record_backed_entries
    desktop = RedmineGttSync::OAuth.ensure_qtask_application
    mobile = RedmineGttSync::OAuth.ensure_mobile_application
    ad = RedmineGttSync::OAuth.advertisement(
      'https://demo.example.org',
      client_id: desktop.uid, mobile_client_id: mobile.uid
    )

    # Back-compat: released QTask reads the top-level client_id.
    assert_equal desktop.uid, ad[:client_id]
    assert_equal %i[desktop mobile], ad[:clients].keys

    assert_equal desktop.uid, ad[:clients][:desktop][:client_id]
    assert_equal [RedmineGttSync::OAuth::QTASK_REDIRECT_URI],
                 ad[:clients][:desktop][:redirect_uris]

    assert_equal mobile.uid, ad[:clients][:mobile][:client_id]
    assert_equal [RedmineGttSync::OAuth::MOBILE_REDIRECT_URI],
                 ad[:clients][:mobile][:redirect_uris]
    assert_equal RedmineGttSync::OAuth::SCOPES, ad[:clients][:mobile][:scopes]
  end

  def test_client_entry_reflects_admin_customizations
    mobile = RedmineGttSync::OAuth.ensure_mobile_application
    # An admin may add an app-link redirect and narrow the allowlist; the
    # advertised entry must mirror the record, not the plugin defaults.
    mobile.update!(
      redirect_uri: "georeport://oauth/callback\nhttps://app.example.org/oauth",
      scopes: 'view_issues use_gtt_sync'
    )
    entry = RedmineGttSync::OAuth.client_entry(mobile.uid)
    assert_equal ['georeport://oauth/callback', 'https://app.example.org/oauth'],
                 entry[:redirect_uris]
    assert_equal %w[view_issues use_gtt_sync], entry[:scopes]
  end

  def test_client_entry_never_resolves_a_confidential_app
    confidential = Doorkeeper::Application.create!(
      name: 'Secret', redirect_uri: 'https://x.example.org/cb',
      scopes: 'view_issues', confidential: true
    )
    assert_nil RedmineGttSync::OAuth.client_entry(confidential.uid)
    assert_nil RedmineGttSync::OAuth.client_entry('')
    assert_nil RedmineGttSync::OAuth.client_entry('unknown')
  end
end
