# frozen_string_literal: true

require "spec_helper"
require "pp"

RSpec.describe YoutubeRb::Transcript::YouTubeTranscriptApi do
  let(:video_id) { "-sjI6xECTYo" }
  let(:watch_url) { "https://www.youtube.com/watch?v=#{video_id}" }
  let(:player_url) { "https://www.youtube.com/youtubei/v1/player?key=test" }
  let(:track_url) { "https://www.youtube.com/api/timedtext?v=#{video_id}" }
  let(:html) { '"INNERTUBE_API_KEY":"test"' }
  let(:track) { { "languageCode" => "en", "baseUrl" => track_url, "isTranslatable" => true } }
  let(:renderer) { { "captionTracks" => [track] } }
  let(:player) { { "captions" => { "playerCaptionsTracklistRenderer" => renderer } } }
  let(:api) { described_class.new }

  before do
    stub_request(:get, watch_url).to_return(body: html)
    stub_request(:post, player_url).to_return(body: player.to_json)
    stub_request(:get, track_url).to_return(body: "<transcript/>")
  end

  describe "proxy configuration" do
    let(:config_class) { YoutubeRb::Transcript::GenericProxyConfig }
    let(:config) { config_class.new(https_url: "http://user:secret@proxy.test:3128") }

    it "applies the configured proxy to the default connection without exposing credentials in inspect" do
      client = described_class.new(proxy_config: config).instance_variable_get(:@http_client)
      expect(client.proxy.uri.host).to eq("proxy.test")
      expect(client.proxy.uri.port).to eq(3128)
      expect(client.proxy.password).to eq("secret")
      expect(config.inspect).not_to include("secret")
    end

    it "keeps credentials out of inspect, pp and to_s output" do
      [0, 1].each do |max_retries|
        proxied = described_class.new(proxy_config: config, max_retries: max_retries)
        list = proxied.list(video_id)
        connection = proxied.instance_variable_get(:@http_client)
        [proxied, list, list.first, connection].each do |object|
          expect(object.inspect).not_to include("secret")
          expect(object.pretty_inspect).not_to include("secret")
        end
        proxy = (connection.respond_to?(:proxy) ? connection : connection.instance_variable_get(:@client)).proxy
        expect(proxy.to_s).not_to include("secret")
      end
    end

    it "prefers the HTTPS destination setting when both URLs are provided" do
      proxy = config_class.new(http_url: "http://fallback.test", https_url: "http://preferred.test")
      expect(proxy.to_faraday_options).to eq(proxy: "http://preferred.test")
    end

    it "repeats a blocked listing up to retries_when_blocked total attempts" do
      blocked = { "playabilityStatus" => { "status" => "LOGIN_REQUIRED",
                                           "reason" => "Sign in to confirm you're not a bot" } }
      stub_request(:post, player_url).to_return(body: blocked.to_json)
      proxy = config_class.new(http_url: "http://proxy.test", retries_when_blocked: 2)

      expect { described_class.new(proxy_config: proxy).list(video_id) }
        .to raise_error(YoutubeRb::Transcript::RequestBlocked)
      expect(a_request(:get, watch_url)).to have_been_made.twice
    end

    it "bounds the total attempts on blocked responses" do
      [-1, 11].each do |count|
        expect { config_class.new(http_url: "http://proxy.test", retries_when_blocked: count) }
          .to raise_error(ArgumentError, /retries_when_blocked/)
      end
    end

    it "rejects a non-integer attempt count", :invalid_arguments do
      expect { config_class.new(http_url: "http://proxy.test", retries_when_blocked: "3") }
        .to raise_error(ArgumentError, /retries_when_blocked/)
    end

    it "uses the HTTP fallback for HTTPS destinations" do
      proxy = config_class.new(http_url: "http://fallback.test:8000")
      client = described_class.new(proxy_config: proxy).instance_variable_get(:@http_client)
      expect(client.proxy.uri.host).to eq("fallback.test")
    end

    it "leaves an injected client's proxy in place" do
      client = Faraday.new(proxy: "http://custom.test:1234")
      described_class.new(http_client: client, proxy_config: config)
      expect(client.proxy.uri.host).to eq("custom.test")
    end

    it "rejects missing or malformed URLs without disclosing credentials" do
      [nil, "", "socks://user:secret@proxy.test", "http://bad secret", "http://"].each do |url|
        expect { config_class.new(https_url: url) }.to raise_error(ArgumentError, /proxy URL/) do |error|
          expect(error.message).not_to include("secret")
        end
      end
    end
  end

  describe "transient errors" do
    let(:api) { described_class.new(max_retries: 2) }

    before { allow(Kernel).to receive(:sleep) }

    it "backs off between attempts and retries only the failing request" do
      watch = stub_request(:get, watch_url).to_raise(Faraday::TimeoutError).then
                                           .to_return(status: 503).then.to_return(body: html)
      expect(api.fetch(video_id).snippets).to be_empty
      expect(Kernel).to have_received(:sleep).with(0.25).ordered
      expect(Kernel).to have_received(:sleep).with(0.5).ordered
      expect(watch).to have_been_requested.times(3)
    end

    it "retries the read-only player POST and the transcript GET independently" do
      post = stub_request(:post, player_url).to_return(status: 502).then.to_return(body: player.to_json)
      get = stub_request(:get, track_url).to_return(status: 504).then.to_return(body: "<transcript/>")
      expect(api.fetch(video_id).snippets).to be_empty
      expect(post).to have_been_requested.twice
      expect(get).to have_been_requested.twice
      expect(a_request(:get, watch_url)).to have_been_made.once
    end

    it "preserves the last transport error when the budget runs out" do
      watch = stub_request(:get, watch_url).to_raise(Faraday::ConnectionFailed)
      expect { api.list(video_id) }.to raise_error(YoutubeRb::Transcript::YouTubeRequestFailed) do |error|
        expect(error.cause).to be_a(Faraday::ConnectionFailed)
      end
      expect(watch).to have_been_requested.times(3)
    end

    it "does not use transient retries for rate limits" do
      watch = stub_request(:get, watch_url).to_return(status: 429)
      expect { api.list(video_id) }.to raise_error(YoutubeRb::Transcript::IpBlocked)
      expect(watch).to have_been_requested.once
    end

    it "handles retryable statuses raised by custom Faraday middleware" do
      client = Faraday.new do |conn|
        conn.response :raise_error
        conn.adapter Faraday.default_adapter
      end
      watch = stub_request(:get, watch_url).to_return(status: 500).then.to_return(body: html)
      result = described_class.new(http_client: client, max_retries: 1).fetch(video_id)
      expect(result.video_id).to eq(video_id)
      expect(watch).to have_been_requested.twice
    end

    it "does not retry a proxy that refuses the tunnel" do
      refusal = Net::HTTPClientException.new(
        '407 "Proxy Authentication Required"',
        Net::HTTPProxyAuthenticationRequired.new("1.1", "407", "Proxy Authentication Required")
      )
      watch = stub_request(:get, watch_url).to_raise(Faraday::ConnectionFailed.new(refusal))
      expect { api.list(video_id) }.to raise_error(YoutubeRb::Transcript::YouTubeRequestFailed)
      expect(watch).to have_been_requested.once
      expect(Kernel).not_to have_received(:sleep)
    end

    it "retries a proxy that is temporarily unavailable" do
      unavailable = Net::HTTPFatalError.new(
        '503 "Service Unavailable"',
        Net::HTTPServiceUnavailable.new("1.1", "503", "Service Unavailable")
      )
      watch = stub_request(:get, watch_url).to_raise(Faraday::ConnectionFailed.new(unavailable))
                                           .then.to_return(body: html)
      expect(api.fetch(video_id).snippets).to be_empty
      expect(watch).to have_been_requested.twice
    end

    it "does not retry certificate errors" do
      watch = stub_request(:get, watch_url).to_raise(Faraday::SSLError)
      expect { api.list(video_id) }.to raise_error(YoutubeRb::Transcript::YouTubeRequestFailed)
      expect(watch).to have_been_requested.once
    end

    it "does not retry by default" do
      watch = stub_request(:get, watch_url).to_return(status: 503)
      expect { described_class.new.list(video_id) }.to raise_error(YoutubeRb::Transcript::YouTubeRequestFailed)
      expect(watch).to have_been_requested.once
    end

    it "limits the retry budget" do
      [-1, 6].each do |value|
        expect { described_class.new(max_retries: value) }.to raise_error(ArgumentError)
      end
    end

    it "rejects a non-integer retry budget", :invalid_arguments do
      [1.5, nil].each do |value|
        expect { described_class.new(max_retries: value) }.to raise_error(ArgumentError)
      end
    end
  end

  describe "player response validation" do
    it "reads simpleText for tracks and translations" do
      track["name"] = { "simpleText" => "English" }
      renderer["translationLanguages"] = [{ "languageCode" => "ko", "languageName" => { "simpleText" => "Korean" } }]
      stub_request(:post, player_url).to_return(body: player.to_json)
      metadata = api.list(video_id).first
      expect(metadata.language).to eq("English")
      expect(metadata.translate("ko").language).to eq("Korean")
    end

    it "rejects malformed player structures with the video ID" do
      [nil, [], { "playabilityStatus" => 42 }, { "captions" => [] },
       { "captions" => { "playerCaptionsTracklistRenderer" => false } }].each do |invalid|
        stub_request(:post, player_url).to_return(body: invalid.to_json)
        expect { api.list(video_id) }.to raise_error(YoutubeRb::Transcript::YouTubeDataUnparsable) do |error|
          expect(error.video_id).to eq(video_id)
        end
      end
    end

    it "rejects invalid tracks and translations before downloading any captions" do
      [{ "captionTracks" => nil }, { "captionTracks" => [nil] }, { "captionTracks" => {} },
       { "captionTracks" => [track.merge("languageCode" => "")] },
       { "captionTracks" => [track.merge("baseUrl" => "invalid")] },
       { "translationLanguages" => [false] }].each do |invalid|
        response = { "captions" => { "playerCaptionsTracklistRenderer" => renderer.merge(invalid) } }
        stub_request(:post, player_url).to_return(body: response.to_json)
        expect { api.fetch(video_id) }.to raise_error(YoutubeRb::Transcript::YouTubeDataUnparsable)
      end
      expect(a_request(:get, track_url)).not_to have_been_made
    end
  end

  describe "video ID validation" do
    it "rejects malformed ID strings before any request" do
      ["", "short", "012345678901", "1234567890&", "1234567890\n", watch_url].each do |invalid|
        expect { api.list(invalid) }.to raise_error(YoutubeRb::Transcript::InvalidVideoId) do |error|
          expect(error.video_id).to eq(invalid)
        end
      end
      expect(a_request(:any, /.*/)).not_to have_been_made
    end

    it "rejects non-string IDs before any request", :invalid_arguments do
      [nil, 123].each do |invalid|
        expect { api.list(invalid) }.to raise_error(YoutubeRb::Transcript::InvalidVideoId) do |error|
          expect(error.video_id).to eq(invalid)
        end
      end
      expect(a_request(:any, /.*/)).not_to have_been_made
    end

    it "continues after an invalid ID in a batch", :invalid_arguments do
      outcomes = {}
      results = api.fetch_all([nil, video_id], continue_on_error: true) { |id, result| outcomes[id] = result }
      expect(outcomes[nil]).to be_a(YoutubeRb::Transcript::InvalidVideoId)
      expect(results.keys).to eq([video_id])
    end
  end
end
