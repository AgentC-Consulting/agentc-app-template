require "../request_helper"

# Counts the tries to sign in, by the route that Amber's router chose for the
# request. Amber settles the route before the first pipe runs, so every address
# of the sign-in action counts, and a request refused before that does not.
class CountSignIns < Amber::Pipe::Base
  # Puts a counter in front of every pipeline. The specs call it once, before
  # the pipelines are prepared.
  def self.watch(app : Amber::Pipe::Pipeline) : Nil
    app.pipeline.each_value(&.unshift(new))
  end

  def call(context : HTTP::Server::Context) : Nil
    route = context.request.matched_route.payload?
    RequestHelper.count_sign_in if route && route.controller == "Public::SessionController" && route.action == :create
    call_next(context)
  end
end
