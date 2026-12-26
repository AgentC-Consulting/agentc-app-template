require "micrate"
require "grant"
require "grant/adapter/pg"
require "../config/database_url"

environment = ENV["APP_ENV"]? || ENV["AMBER_ENV"]? || "development"
Micrate.connection_url = DatabaseUrl.for_environment(environment, DatabaseUrl::Settings.from_env)
Micrate::Cli.run
