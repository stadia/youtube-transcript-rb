# frozen_string_literal: true

require "uri"

module YoutubeRb
  module Transcript
    # YouTube requests use HTTPS. The HTTP proxy is a fallback for that destination.
    class GenericProxyConfig
      attr_reader :retries_when_blocked

      def initialize(http_url: nil, https_url: nil, retries_when_blocked: 0)
        unless retries_when_blocked.is_a?(Integer) && retries_when_blocked.between?(0, 10)
          raise ArgumentError, "retries_when_blocked must be an integer from 0 to 10"
        end

        @retries_when_blocked = retries_when_blocked
        @url = validate_url(https_url || http_url)
      end

      def to_faraday_options
        { proxy: @url }
      end

      def inspect
        "#<#{self.class} proxy=[REDACTED]>"
      end

      private

      def validate_url(url)
        uri = URI.parse(url) if url.is_a?(String)
        return url.dup.freeze if uri.is_a?(URI::HTTP) && !uri.host.to_s.empty? && uri.port.between?(1, 65_535) &&
                                 ["", "/"].include?(uri.path) && !uri.query && !uri.fragment

        raise ArgumentError, "Invalid proxy URL"
      rescue URI::Error
        raise ArgumentError, "Invalid proxy URL", cause: nil
      end
    end
  end
end
