# frozen_string_literal: true

require "spec_helper"

# Issue #8: an intermittent YouTubeDataUnparsable could not be diagnosed because the error
# did not say which response or field failed. These specs pin the detail for each stage.
RSpec.describe YoutubeRb::Transcript::YouTubeDataUnparsable do
  let(:video_id) { "-sjI6xECTYo" }
  let(:watch_url) { "https://www.youtube.com/watch?v=#{video_id}" }
  let(:player_url) { "https://www.youtube.com/youtubei/v1/player?key=test" }
  let(:track_url) { "https://www.youtube.com/api/timedtext?v=#{video_id}&signature=SECRETSIG" }
  let(:html) { '<html><head><title>Example - YouTube</title></head>"INNERTUBE_API_KEY":"test"</html>' }
  let(:track) { { "languageCode" => "en", "baseUrl" => track_url } }
  let(:renderer) { { "captionTracks" => [track] } }
  let(:player) { { "captions" => { "playerCaptionsTracklistRenderer" => renderer } } }
  let(:api) { YoutubeRb::Transcript::YouTubeTranscriptApi.new }

  before do
    stub_request(:get, watch_url).to_return(body: html)
    stub_request(:post, player_url).to_return(body: player.to_json)
    stub_request(:get, track_url).to_return(body: "<transcript/>")
  end

  def detail_of
    yield
    raise "expected YouTubeDataUnparsable"
  rescue described_class => e
    expect(e.video_id).to eq(video_id)
    expect(e.message).to include("Details: #{e.detail}")
    e.detail
  end

  describe "the error" do
    it "keeps the previous message when no detail is given" do
      error = described_class.new(video_id)
      expect(error.detail).to be_nil
      expect(error.message).not_to include("Details:")
    end
  end

  describe "watch page" do
    it "reports a page without an API key with its size and title" do
      page = "<html><head><title>Before you continue</title></head><body>no key</body></html>"
      stub_request(:get, watch_url).to_return(body: page)
      expect(detail_of { api.list(video_id) })
        .to eq("watch page has no INNERTUBE_API_KEY (#{page.bytesize} bytes, title: \"Before you continue\")")
    end

    it "reports a page without a title" do
      stub_request(:get, watch_url).to_return(body: "<html></html>")
      expect(detail_of { api.list(video_id) }).to eq("watch page has no INNERTUBE_API_KEY (13 bytes, title: none)")
    end
  end

  describe "player response" do
    it "reports a body that is not JSON without echoing it" do
      stub_request(:post, player_url).to_return(body: "<html>secret page</html>")
      detail = detail_of { api.list(video_id) }
      expect(detail).to eq("player response is not JSON (24 bytes)")
    end

    it "names the field whose structure is wrong" do
      {
        [] => "player response is not a JSON object",
        { "playabilityStatus" => 1 } => "playabilityStatus is not a JSON object",
        { "captions" => [] } => "captions is not a JSON object",
        { "captions" => { "playerCaptionsTracklistRenderer" => 1 } } =>
          "playerCaptionsTracklistRenderer is not a JSON object"
      }.each do |body, expected|
        stub_request(:post, player_url).to_return(body: body.to_json)
        expect(detail_of { api.list(video_id) }).to eq(expected)
      end
    end

    it "names the track or translation entry that is invalid" do
      {
        { "captionTracks" => {} } => "captionTracks is not an array",
        { "captionTracks" => [1] } => "captionTracks[0] is not a JSON object",
        { "captionTracks" => [track, track.merge("languageCode" => "e n")] } =>
          'captionTracks[1] has an invalid languageCode: "e n"',
        { "captionTracks" => [track.merge("baseUrl" => track_url.sub("https", "http"))] } =>
          "captionTracks[0] has no valid HTTPS baseUrl",
        { "translationLanguages" => [{ "languageName" => {} }] } =>
          "translationLanguages[0] has an invalid languageCode: nil"
      }.each do |change, expected|
        response = { "captions" => { "playerCaptionsTracklistRenderer" => renderer.merge(change) } }
        stub_request(:post, player_url).to_return(body: response.to_json)
        detail = detail_of { api.list(video_id) }
        expect(detail).to eq(expected)
        expect(detail).not_to include("SECRETSIG")
      end
    end
  end

  describe "transcript" do
    it "includes the XML parser's reason" do
      stub_request(:get, track_url).to_return(body: "<html>oops</html>")
      expect(detail_of { api.fetch(video_id) }).to eq("transcript XML: Expected a transcript root")
    end

    it "reports a response without a body" do
      stub_request(:get, track_url).to_return(body: nil)
      expect(detail_of { api.fetch(video_id) }).to start_with("transcript XML: ")
    end
  end
end
