# frozen_string_literal: true

require_relative "lib/youtube_rb/version"

Gem::Specification.new do |spec|
  spec.name = "youtube-transcript-rb"
  spec.version = YoutubeRb::VERSION
  spec.authors = ["jeff.dean"]
  spec.email = ["stadia@gmail.com"]

  spec.summary = "Fetch YouTube video transcripts and subtitles"
  spec.description = "A Ruby library to retrieve transcripts/subtitles for YouTube videos. Port of the Python youtube-transcript-api."
  spec.homepage = "https://github.com/stadia/youtube-transcript-rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata["bug_tracker_uri"] = "https://github.com/stadia/youtube-transcript-rb/issues"
  spec.metadata["documentation_uri"] = "https://github.com/stadia/youtube-transcript-rb#readme"
  spec.metadata["changelog_uri"] = "https://github.com/stadia/youtube-transcript-rb/blob/main/CHANGELOG.md"
  spec.metadata['rubygems_mfa_required'] = 'true'

  # Only ship the library, its type signatures, and the license/readme/changelog.
  # Specs, planning docs, and lint config stay out of the gem.
  # sig/youtube_rb/transcript/internal.rbs types private constants for rake rbs:* only;
  # shipping it would present them to type checkers as public API.
  spec.files = (Dir["lib/**/*.rb", "sig/**/*.rbs", "LICENSE", "README.md", "CHANGELOG.md"] -
                ["sig/youtube_rb/transcript/internal.rbs"]).sort
  spec.require_paths = ["lib"]

  # Runtime dependencies
  spec.add_dependency "faraday", "~> 2.0"
  spec.add_dependency "faraday-follow_redirects", "~> 0.3"
  spec.add_dependency "nokogiri", "~> 1.15"

  # For more information and examples about making a new gem, check out our
  # guide at: https://bundler.io/guides/creating_gem.html
end
