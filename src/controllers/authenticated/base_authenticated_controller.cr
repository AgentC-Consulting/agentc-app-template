class Authenticated::BaseAuthenticatedController < ApplicationController
  def current_user : CurrentUser
    context.current_user || raise Amber::Exceptions::Forbidden.new("Please Sign In")
  end
end
