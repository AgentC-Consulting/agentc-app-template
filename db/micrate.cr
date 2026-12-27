require "micrate"
require "grant"
require "grant/adapter/pg"
require "../config/database_url"

environment = DatabaseUrl.environment_name
Micrate.connection_url = DatabaseUrl.for_environment(environment)
Micrate::Cli.run
