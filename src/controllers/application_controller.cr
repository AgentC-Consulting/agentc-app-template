class ApplicationController < Amber::Controller::Base
  # Returns the current user (Users::Regular or Users::Admin)
  def current_user : CurrentUser?
    context.current_user
  end

  def logged_in? : Bool
    !current_user.nil?
  end
end
