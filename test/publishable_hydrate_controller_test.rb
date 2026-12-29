# frozen_string_literal: true

require "test_helper"
require "open3"

class PublishableHydrateControllerTest < Minitest::Test
  def test_hydrate_controller_honors_the_hint_cookie_and_json_contract
    harness = File.expand_path("js/publishable_hydrate_controller_harness.mjs", __dir__)
    stdout, stderr, status = Open3.capture3(
      "node",
      harness,
      chdir: File.expand_path("..", __dir__)
    )

    assert status.success?, "hydrate controller harness failed:\n#{stdout}\n#{stderr}"
    assert_includes stdout, "publishable hydrate controller contract ok"
  end
end
