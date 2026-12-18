# frozen_string_literal: true

require "open3"
require "rbconfig"

RSpec.describe YoutubeRb do
  %w[youtube_rb/transcript youtube-transcript-rb].each do |entrypoint|
    it "loads formatters when requiring #{entrypoint} alone" do
      output, status = Open3.capture2e(
        RbConfig.ruby, "-I#{File.expand_path('../lib', __dir__)}", "-r#{entrypoint}",
        "-e", "YoutubeRb::Formatters::JSONFormatter.new"
      )

      expect(status).to be_success, output
    end
  end
end
