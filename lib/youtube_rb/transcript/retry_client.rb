# frozen_string_literal: true

module YoutubeRb
  module Transcript
    # Only used for reads: watch HTML, the player query and timed text.
    class RetryClient
      TRANSIENT_STATUSES = [500, 502, 503, 504].freeze

      def initialize(client, max_retries)
        @client = client
        @max_retries = max_retries
      end

      def get(url, &)
        with_retries { @client.get(url, &) }
      end

      def post(url, &)
        with_retries { @client.post(url, &) }
      end

      private

      def with_retries
        attempt = 0
        loop do
          begin
            response = yield
            return response unless attempt < @max_retries && TRANSIENT_STATUSES.include?(response.status)
          rescue Faraday::TimeoutError, Faraday::ConnectionFailed => e
            raise if attempt >= @max_retries || proxy_refused?(e)
          rescue Faraday::ServerError => e
            raise unless attempt < @max_retries && TRANSIENT_STATUSES.include?(e.response_status)
          end

          Kernel.sleep(0.25 * (2**attempt))
          attempt += 1
        end
      end

      # A proxy that answers the HTTPS tunnel request with an HTTP status (for example 407 for
      # bad credentials) surfaces as ConnectionFailed wrapping a Net::HTTP exception. Only its
      # transient 5xx answers are worth retrying.
      def proxy_refused?(error)
        cause = error.wrapped_exception
        response = cause.response if cause.respond_to?(:response)
        response.respond_to?(:code) && !TRANSIENT_STATUSES.include?(response.code.to_i)
      end
    end
    private_constant :RetryClient
  end
end
