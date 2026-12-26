require "grant"
require "grant/adapter/pg"
require "./database_url"

{% if @top_level.has_constant? "Spec" %}
  APP_ENV = "test"
{% else %}
  APP_ENV = ENV["APP_ENV"]? || ENV["AMBER_ENV"]? || "development"
{% end %}

Grant::Connections << Grant::Adapter::Pg.new(
  name: "pg",
  url: DatabaseUrl.for_environment(APP_ENV, DatabaseUrl::Settings.from_env)
)
