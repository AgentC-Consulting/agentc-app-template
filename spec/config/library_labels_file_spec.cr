require "spec"
require "beryl"

# library_labels_spec.cr is the same file in every app. A change to it is made in
# every app, with the new SHA-256 here; this app's own facts stand in
# libraries_without_commit.yml.
describe "library_labels_spec.cr" do
  it "is the shared file, byte for byte" do
    Beryl::Crypto::V1::SHA256.digest(File.read("spec/config/library_labels_spec.cr").to_slice).hexstring.should eq(
      "b9f1d6c6c20470774c300e0f7b238bf37400ef23e2a7649c8d85d968ea3511b8")
  end
end
