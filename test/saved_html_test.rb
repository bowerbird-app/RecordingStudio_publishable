# frozen_string_literal: true

require "test_helper"
begin
  require "recording_studio_cache"
rescue LoadError
  nil
end

class SavedHtmlTest < Minitest::Test
  FakeFormat = Struct.new(:symbol)
  FakeRequest = Struct.new(:format, :env)
  FakeResponse = Struct.new(:body, :media_type, :successful) do
    def successful?
      successful
    end
  end

  def setup
    @saved_html = RecordingStudioPublishable::SavedHtml
  end

  def test_parent_recording_for_accepts_a_wrapper_and_rejects_a_blank_object
    recording = Object.new
    wrapper = Struct.new(:recording).new(recording)

    assert_equal recording, @saved_html.parent_recording_for(wrapper)
    assert_nil @saved_html.parent_recording_for(Object.new)
    assert_nil @saved_html.parent_recording_for(nil)
  end

  def test_html_request_accepts_html_and_rejects_json
    assert @saved_html.html_request?(fake_controller)
    refute @saved_html.html_request?(fake_controller(format: :json))
  end

  def test_preview_and_rebuild_flags
    assert @saved_html.preview?(fake_controller(preview: true))
    refute @saved_html.preview?(fake_controller)
    assert @saved_html.rebuilding?(fake_controller(rebuild: true))
    refute @saved_html.rebuilding?(fake_controller)
  end

  def test_live_requires_a_currently_published_publishable
    assert @saved_html.live?(fake_controller)
    refute @saved_html.live?(fake_controller(published: false))
  end

  def test_anonymous_is_false_when_the_controller_is_signed_in
    refute @saved_html.anonymous?(fake_controller(signed_in: true))
    assert @saved_html.anonymous?(fake_controller)
  end

  def test_successful_html_requires_a_success_html_body
    assert @saved_html.successful_html?(fake_controller)
    refute @saved_html.successful_html?(fake_controller(body: ""))
    refute @saved_html.successful_html?(fake_controller(success: false))
    refute @saved_html.successful_html?(fake_controller(media_type: "application/json"))
  end

  def test_serve_and_store_skip_ineligible_controllers
    controller = fake_controller(published: false)

    assert_nil @saved_html.serve(controller)
    assert_nil @saved_html.store_from(controller)
  end

  def test_rebuild_returns_when_the_recording_is_missing
    assert_nil @saved_html.rebuild!(nil)
    assert_nil @saved_html.delete_for(nil)
  end

  def test_rebuildable_is_false_without_a_live_opted_in_page
    recording = Struct.new(:currently_published, :recordable, :publishable_public_path)
                      .new(false, Object.new, "/published/x")
    recording.define_singleton_method(:currently_published?) { currently_published }

    refute @saved_html.rebuildable?(recording)
  end

  def test_stamp_formats_a_time_and_a_plain_value
    time = Time.utc(2026, 12, 20, 1, 2, 3)

    assert_equal "2026-12-20T01:02:03.000000Z", @saved_html.stamp(time)
    assert_equal "plain", @saved_html.stamp("plain")
  end

  def test_rebuild_headers_ask_for_html
    assert_equal "text/html", @saved_html.rebuild_headers.fetch("Accept")
    assert_includes @saved_html.rebuild_user_agent, "Chrome"
  end

  def test_serve_renders_the_saved_html
    controller = fake_controller
    rendered = []
    controller.define_singleton_method(:render) { |**kwargs| rendered << kwargs }

    @saved_html.stub(:serve?, true) do
      @saved_html.stub(:read_for, "<html>saved</html>") do
        assert @saved_html.serve(controller)
      end
    end

    assert_equal "<html>saved</html>", rendered.first.fetch(:html)
    assert_equal false, rendered.first.fetch(:layout)
  end

  def test_serve_returns_when_the_saved_copy_is_blank
    @saved_html.stub(:serve?, true) do
      @saved_html.stub(:read_for, "") do
        assert_nil @saved_html.serve(fake_controller)
      end
    end
  end

  def test_store_from_writes_a_successful_html_body
    written = []
    @saved_html.stub(:store?, true) do
      @saved_html.stub(:write_for, ->(_controller, html) { written << html }) do
        @saved_html.store_from(fake_controller)
      end
    end

    assert_equal ["<html>page</html>"], written
  end

  def test_write_and_read_use_recording_studio_cache
    skip unless defined?(RecordingStudioCache)

    recording = fake_recording
    stored = {}
    RecordingStudioCache.stub(:write, ->(*args, **kwargs) { stored[:write] = [args, kwargs] }) do
      RecordingStudioCache.stub(:read, "<html>cached</html>") do
        RecordingStudioCache.stub(:delete, true) do
          @saved_html.write(recording, "<html>cached</html>")
          controller = fake_controller
          controller.instance_variable_set(:@parent_recording, recording)
          assert_equal "<html>cached</html>", @saved_html.read_for(controller)
          @saved_html.delete_for(recording)
        end
      end
    end

    args, kwargs = stored.fetch(:write)
    assert_equal recording, args[0]
    assert_equal :publishable_saved_html, args[1]
    assert_equal "<html>cached</html>", args[2]
    assert_nil kwargs[:expires_in]
  end

  def test_rebuild_writes_fresh_html_for_a_live_opted_in_page
    recording = fake_recording(published: true)
    written = []

    @saved_html.stub(:delete_for, true) do
      @saved_html.stub(:rebuildable?, true) do
        @saved_html.stub(:render_anonymous_html, "<html>fresh</html>") do
          @saved_html.stub(:write, ->(_recording, html) { written << html }) do
            @saved_html.rebuild!(recording)
          end
        end
      end
    end

    assert_equal ["<html>fresh</html>"], written
  end

  def test_rebuildable_requires_cache_a_live_page_and_an_opt_in
    skip unless @saved_html.cache_available?

    live = fake_recording(published: true)
    draft = fake_recording(published: false)

    assert @saved_html.rebuildable?(live)
    refute @saved_html.rebuildable?(draft)
  end

  def test_render_anonymous_html_returns_when_the_path_is_blank
    recording = fake_recording(path: nil)

    assert_nil @saved_html.render_anonymous_html(recording)
  end

  def test_signed_in_check_rescues_a_broken_controller
    controller = fake_controller
    controller.define_singleton_method(:user_signed_in?) { raise "no session" }

    refute @saved_html.signed_in?(controller)
  end

  def test_store_and_rebuild_rescue_cache_errors
    skip unless defined?(RecordingStudioCache)

    recording = fake_recording
    controller = fake_controller
    controller.instance_variable_set(:@parent_recording, recording)

    RecordingStudioCache.stub(:read, ->(*) { raise "cache down" }) do
      assert_nil @saved_html.read_for(controller)
    end
    RecordingStudioCache.stub(:write, ->(*) { raise "cache down" }) do
      assert_nil @saved_html.write(recording, "<html>cached</html>")
    end
    RecordingStudioCache.stub(:delete, ->(*) { raise "cache down" }) do
      assert_nil @saved_html.delete_for(recording)
    end
    @saved_html.stub(:anonymous_session, -> { raise "no app" }) do
      assert_nil @saved_html.render_anonymous_html(recording)
    end
  end

  def test_rebuild_job_skips_a_missing_recording
    skip unless defined?(RecordingStudio::Recording)

    job = RecordingStudioPublishable::SavedHtmlRebuildJob.new
    called = []

    @saved_html.stub(:rebuild!, ->(recording) { called << recording }) do
      job.perform("missing")
    end

    assert_empty called
  end

  private

  def fake_recording(published: true, path: "/blogs/1/saved")
    recordable = Struct.new(:updated_at, :publishable_saved_html).new(
      Time.utc(2026, 12, 20),
      RecordingStudioPublishable::SavedHtmlPolicy.new
    )
    publishable = Struct.new(:id, :updated_at).new("pub-1", Time.utc(2026, 12, 20))
    recording = Object.new
    recording.define_singleton_method(:currently_published?) { published }
    recording.define_singleton_method(:recordable) { recordable }
    recording.define_singleton_method(:current_publishable) { publishable }
    recording.define_singleton_method(:publishable_public_path) { path }
    recording.define_singleton_method(:recording) { recording }
    recording
  end

  def fake_controller(options = {})
    format = options.fetch(:format, :html)
    preview = options.fetch(:preview, false)
    rebuild = options.fetch(:rebuild, false)
    published = options.fetch(:published, true)
    signed_in = options.fetch(:signed_in, false)
    body = options.fetch(:body, "<html>page</html>")
    success = options.fetch(:success, true)
    media_type = options.fetch(:media_type, "text/html")

    publishable = Struct.new(:currently_published).new(published)
    publishable.define_singleton_method(:currently_published?) { currently_published }
    controller = Object.new
    controller.instance_variable_set(:@publishable_preview, preview)
    controller.instance_variable_set(:@publishable, publishable)
    request = FakeRequest.new(FakeFormat.new(format), { @saved_html::REBUILD_KEY => rebuild })
    response = FakeResponse.new(body, media_type, success)
    controller.define_singleton_method(:request) { request }
    controller.define_singleton_method(:response) { response }
    controller.define_singleton_method(:user_signed_in?) { signed_in }
    controller
  end
end
