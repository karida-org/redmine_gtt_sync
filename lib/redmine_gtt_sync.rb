# frozen_string_literal: true

# Namespace root for the plugin's library code. Each concern lives in its own
# file under lib/redmine_gtt_sync/; only genuinely shared helpers belong here.
module RedmineGttSync
  # The instance's canonical origin (from Redmine's own settings, not the
  # request host), so IRIs and advertised OAuth endpoints are stable regardless
  # of how a request arrived (proxy, tunnel, container-internal hostname).
  # Single definition: the controllers and the capabilities probe all delegate
  # here so the concept cannot drift.
  def self.canonical_base_url
    "#{Setting.protocol}://#{Setting.host_name}"
  end

  # Whether +user+ may use the integration somewhere: use_gtt_sync in at least
  # one visible project that has the gtt_sync module enabled. For the places
  # that are not about one project (publishing a location, the Connect page).
  #
  # Redmine's own global check is not enough: it asks only whether one of the
  # user's roles, the built-in Non member role included, carries the permission,
  # and never looks at modules. It also misses the roles that a member gets in
  # other public projects through the "Non member users" group.
  #
  # An OAuth token's scopes are not checked here; the API controller does that
  # for every request (require_token_scopes).
  def self.usable_by?(user)
    Project.allowed_to(user, :use_gtt_sync).exists?
  end

  # Whose view a feed page or bundle shows. A request that lost its credentials
  # on the way can still get a valid answer, as the anonymous user, and it then
  # lists only what the public sees. A client compares this with the account it
  # signed in with before it removes anything.
  def self.answered_user(user)
    { 'id' => user.id, 'logged_in' => user.logged? }
  end

  # Who gets the Connect page and its menu entry: everyone who can use the
  # integration, plus administrators, who set it up before any project has the
  # module enabled.
  def self.connect_page_for?(user)
    user.admin? || usable_by?(user)
  end
end
