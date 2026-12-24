# frozen_string_literal: true

require "test_helper"

class HttpCachePolicyTest < Minitest::Test
  def test_public_cache_control_keeps_the_browser_directives
    policy = RecordingStudioPublishable::HttpCachePolicy.new(
      public: true,
      max_age: 300,
      stale_while_revalidate: 60,
      etag: "article"
    )

    assert_predicate policy, :public?
    assert_equal "public, max-age=300, stale-while-revalidate=60", policy.cache_control
    assert_equal "Accept-Encoding", policy.vary_header
  end

  def test_nil_stale_while_revalidate_is_omitted
    policy = RecordingStudioPublishable::HttpCachePolicy.new(public: true, max_age: 45)

    assert_equal "public, max-age=45", policy.cache_control
  end

  def test_edge_options_are_stored_without_changing_browser_cache_control
    policy = RecordingStudioPublishable::HttpCachePolicy.new(
      public: true,
      max_age: 30,
      stale_while_revalidate: 15,
      s_maxage: 120,
      cache_tags: %w[presskit home]
    )

    assert_equal 120, policy.s_maxage
    assert_equal %w[presskit home], policy.cache_tags
    assert_equal "public, max-age=30, stale-while-revalidate=15", policy.cache_control
  end

  def test_private_policy_has_no_cache_control
    policy = RecordingStudioPublishable::HttpCachePolicy.new(public: false, max_age: 30)

    refute_predicate policy, :public?
    assert_nil policy.cache_control
  end
end
