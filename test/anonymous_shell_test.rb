# frozen_string_literal: true

require "test_helper"

class AnonymousShellTest < Minitest::Test
  def setup
    @original_configuration = RecordingStudioPublishable.instance_variable_get(:@configuration)
    RecordingStudioPublishable.reset_configuration!
  end

  def teardown
    RecordingStudioPublishable.instance_variable_set(:@configuration, @original_configuration)
  end

  def test_defaults_leave_the_shell_off
    refute RecordingStudioPublishable.configuration.edge_cache_signed_in_shell?
    refute RecordingStudioPublishable::AnonymousShell.enabled?
    refute RecordingStudioPublishable::AnonymousShell.request?(fake_controller)
  end

  def test_enabled_get_without_bypass_is_a_shell_request
    enable_shell!

    assert RecordingStudioPublishable::AnonymousShell.request?(fake_controller)
    refute RecordingStudioPublishable::AnonymousShell.bypass_cache?(fake_controller)
  end

  def test_origin_query_bypasses_the_shell
    enable_shell!
    controller = fake_controller(query: { "_origin" => "1" })

    refute RecordingStudioPublishable::AnonymousShell.request?(controller)
    assert RecordingStudioPublishable::AnonymousShell.bypass_cache?(controller)
  end

  def test_locale_cookie_bypasses_the_shell
    enable_shell!
    controller = fake_controller(cookies: { "recording_studio_locale" => "fr" })

    refute RecordingStudioPublishable::AnonymousShell.request?(controller)
    assert RecordingStudioPublishable::AnonymousShell.bypass_cache?(controller)
  end

  def test_post_is_not_a_shell_request
    enable_shell!
    controller = fake_controller(method: :post)

    refute RecordingStudioPublishable::AnonymousShell.request?(controller)
    assert RecordingStudioPublishable::AnonymousShell.bypass_cache?(controller)
  end

  def test_head_can_be_a_shell_request
    enable_shell!

    assert RecordingStudioPublishable::AnonymousShell.request?(fake_controller(method: :head))
  end

  def test_active_reads_the_request_env_flag
    request = FakeRequest.new(:get, {}, {})
    request.env[RecordingStudioPublishable::AnonymousShell::ENV_KEY] = true

    assert RecordingStudioPublishable::AnonymousShell.active?(request)
    refute RecordingStudioPublishable::AnonymousShell.active?(FakeRequest.new(:get, {}, {}))
  end

  private

  def enable_shell!
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = true
  end

  def fake_controller(method: :get, query: {}, cookies: {})
    request = FakeRequest.new(method, query, cookies)
    Struct.new(:request).new(request)
  end

  class FakeRequest
    def initialize(method, query, cookies)
      @method = method
      @query = query
      @cookies = cookies
    end

    def get?
      @method == :get
    end

    def head?
      @method == :head
    end

    def query_parameters
      @query
    end

    def env
      @env ||= {}
    end

    attr_reader :cookies
  end
end
