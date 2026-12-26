# Base controller for routes guarded by `AuthenticateUser`.
class Authenticated::BaseAuthenticatedController < ApplicationController
  # Returns the signed-in user, raising `Amber::Exceptions::Forbidden` if absent.
  # collar: none, protected; reached through authenticated actions and authenticated_routes_spec.cr "#current_user"
  protected def current_user : CurrentUser
    context.current_user || raise Amber::Exceptions::Forbidden.new("Please Sign In")
  end
end
