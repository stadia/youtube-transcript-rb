# frozen_string_literal: true

require "uri"

module YoutubeRb
  module Transcript
    # Validate the player response before building downloadable transcript metadata.
    class PlayerData
      def initialize(data, video_id)
        @video_id = video_id
        @data = object(data)
      end

      def playability
        status = @data["playabilityStatus"]
        object(status) unless status.nil?
      end

      def captions
        container = @data["captions"]
        raise TranscriptsDisabled, @video_id if container.nil?

        renderer = object(container)["playerCaptionsTracklistRenderer"]
        raise TranscriptsDisabled, @video_id if renderer.nil? || !object(renderer).key?("captionTracks")

        renderer
      end

      def tracks
        entries("captionTracks").each do |track|
          url = track["baseUrl"]
          uri = URI.parse(url) if url.is_a?(String)
          raise YouTubeDataUnparsable, @video_id unless uri.is_a?(URI::HTTPS) && !uri.host.to_s.empty? && !uri.userinfo
        end
      rescue URI::Error
        raise YouTubeDataUnparsable, @video_id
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

      def object(value)
        raise YouTubeDataUnparsable, @video_id unless value.is_a?(Hash)

        value
      end

      def entries(key)
        entries = @data.fetch(key, [])
        raise YouTubeDataUnparsable, @video_id unless entries.is_a?(Array)

        entries.each do |entry|
          code = object(entry)["languageCode"]
          raise YouTubeDataUnparsable, @video_id unless code.is_a?(String) && /\A[\w-]+\z/.match?(code)
        end
      end
    end
    private_constant :PlayerData
  end
end
