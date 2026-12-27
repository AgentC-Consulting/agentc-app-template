# Base controller providing session-aware helpers for all application controllers.
class ApplicationController < Amber::Controller::Base
  # Returns the signed-in user (`Users::Regular` or `Users::Admin`), or `nil` when anonymous.
  protected def current_user : CurrentUser?
    context.current_user
  end

  # Returns `true` when the request carries a resolved authenticated user.
  protected def logged_in? : Bool
    !current_user.nil?
  end
end
