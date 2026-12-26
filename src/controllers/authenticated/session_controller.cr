class Authenticated::SessionController < ApplicationController
  def destroy : Nil
    session.destroy
    flash[:info] = "Logged out. See ya later!"
    redirect_to "/"
  end
end
