# frozen_string_literal: true

require "faraday"

module YoutubeRb
  module Transcript
    # Translate HTTP failures before handing the body to a format-specific parser.
    module HttpRequest
      def self.body(video_id)
        response = yield
        case response.status
        when 429
          raise IpBlocked, video_id
        when 400..599
          raise YouTubeRequestFailed.new(video_id, StandardError.new("HTTP #{response.status}"))
        end

        response.body
      rescue Faraday::Error => e
        raise YouTubeRequestFailed.new(video_id, e)
      end
    end
    private_constant :HttpRequest
  end
end
