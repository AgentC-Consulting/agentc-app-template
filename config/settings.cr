# HOST and PORT keep the deployment interface of the original template.
Amber::Server.configure do |settings|
  if host = ENV["HOST"]?
    settings.host = host
  end
  if port = ENV["PORT"]?
    settings.port = port.to_i
  end
end
