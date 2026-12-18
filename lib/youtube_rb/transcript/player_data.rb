# frozen_string_literal: true

require "uri"

module YoutubeRb
  module Transcript
    # Validate the player response before building downloadable transcript metadata.
    # Failures name the field (issue #8) but never include caption URLs, which carry signatures.
    class PlayerData
      def initialize(data, video_id)
        @video_id = video_id
        @data = object(data, "player response")
      end

      def playability
        status = @data["playabilityStatus"]
        object(status, "playabilityStatus") unless status.nil?
      end

      def captions
        container = @data["captions"]
        raise TranscriptsDisabled, @video_id if container.nil?

        renderer = object(container, "captions")["playerCaptionsTracklistRenderer"]
        raise TranscriptsDisabled, @video_id if renderer.nil? || !object(renderer, "playerCaptionsTracklistRenderer").key?("captionTracks")

        renderer
      end

      def tracks
        entries("captionTracks").each_with_index do |track, index|
          next if https_url?(track["baseUrl"])

          unparsable("captionTracks[#{index}] has no valid HTTPS baseUrl")
        end
      end

      def translations
        entries("translationLanguages")
      end

      def self.subreasons(status)
        runs = %w[errorScreen playerErrorMessageRenderer subreason runs].reduce(status) do |value, key|
          value[key] if value.is_a?(Hash)
        end
        return [] unless runs.is_a?(Array)

        runs.filter_map { |run| run["text"] if run.is_a?(Hash) && run["text"].is_a?(String) }
      end

      def self.label(name)
        return "" unless name.is_a?(Hash)

        runs = name["runs"]
        first = runs.first if runs.is_a?(Array)
        text = first["text"] if first.is_a?(Hash)
        return text if text.is_a?(String)

        name["simpleText"].is_a?(String) ? name["simpleText"] : ""
      end

      private

      def object(value, field)
        unparsable("#{field} is not a JSON object") unless value.is_a?(Hash)

        value
      end

      def entries(key)
        entries = @data.fetch(key, [])
        unparsable("#{key} is not an array") unless entries.is_a?(Array)

        entries.each_with_index do |entry, index|
          code = object(entry, "#{key}[#{index}]")["languageCode"]
          next if code.is_a?(String) && /\A[\w-]+\z/.match?(code)

          unparsable("#{key}[#{index}] #{language_code_problem(code)}")
        end
      end

      def language_code_problem(code)
        return "has no languageCode" if code.nil?
        return "has an invalid languageCode (#{code.class})" unless code.is_a?(String)

        "has an invalid languageCode: #{code[0, 40].inspect}"
      end

      def https_url?(url)
        uri = URI.parse(url) if url.is_a?(String)
        uri.is_a?(URI::HTTPS) && !uri.host.to_s.empty? && !uri.userinfo
      rescue URI::Error
        false
      end

      def unparsable(detail)
        raise YouTubeDataUnparsable.new(@video_id, detail)
      end
    end
    private_constant :PlayerData
  end
end
