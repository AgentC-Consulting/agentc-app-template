# Ends the authenticated user's session.
class Authenticated::SessionController < ApplicationController
  # Destroys the active session, sets a logout flash notice, and redirects to `/`.
  def destroy : Nil
    session.destroy
    flash[:info] = "Logged out. See ya later!"
    redirect_to "/"
  end
end
