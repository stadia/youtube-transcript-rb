# frozen_string_literal: true

require "faraday"

module YoutubeRb
  module Transcript
    # Translate HTTP failures before handing the body to a format-specific parser.
    module HttpRequest
      # @param video_id [String] the video the request belongs to, used for error reporting
      # @yieldreturn [Faraday::Response] the response of the request made in the block
      # @return [String, nil] the body of a response that is not a 4xx or 5xx
      # @raise [IpBlocked] for HTTP 429
      # @raise [YouTubeRequestFailed] for other 4xx/5xx statuses, and for any Faraday::Error (kept as the cause)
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
