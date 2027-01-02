require "gemma"
require "gemma/grant"
require "../file_storages"

if storages = FileStorages.for_environment(Amber.env.to_s)
  Gemma.configure do |config|
    config.temporary_storage = storages.temporary
    config.permanent_storage = storages.permanent
  end
end

# After `minecart install`, lib/gemma/README.md shows how a model attaches files,
# how it checks their size and type, and how an uploader records image dimensions.
