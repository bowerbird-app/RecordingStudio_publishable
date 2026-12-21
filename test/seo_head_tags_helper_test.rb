# frozen_string_literal: true

require "test_helper"
require "action_view"
require "cgi"
require_relative "../app/helpers/recording_studio_publishable/seo_helper"
require_relative "../app/helpers/recording_studio_publishable/application_helper"

class SeoHeadTagsHelperTest < Minitest::Test
  def setup
    config = RecordingStudioPublishable.configuration
    @previous_site_name = config.site_name
    @previous_social_image = config.default_social_image
    config.site_name = nil
    config.default_social_image = nil
  end

  def teardown
    config = RecordingStudioPublishable.configuration
    config.site_name = @previous_site_name
    config.default_social_image = @previous_social_image
  end

  class ViewContext
    include ActionView::Helpers::TagHelper
    include ActionView::Helpers::OutputSafetyHelper
    include RecordingStudioPublishable::SeoHelper
    include RecordingStudioPublishable::ApplicationHelper

    attr_reader :request, :slots

    def initialize(base_url = "https://example.test")
      @request = Struct.new(:base_url).new(base_url)
      @slots = {}
    end

    def content_for(slot, value = nil)
      if value
        @slots[slot] = value
      else
        @slots[slot]
      end
    end

    def content_for?(slot)
      @slots[slot].present?
    end
  end

  def test_shared_renderer_matches_publishable_head_tags_for_the_same_fields
    view = ViewContext.new
    html = RecordingStudioPublishable::HeadTags.render(
      view,
      {
        description: "Search-friendly description",
        canonical_url: "https://example.test/published/123/launch-checklist",
        robots: "index,follow",
        og_type: "article",
        og_title: "Social headline",
        og_description: "Social description",
        og_url: "https://example.test/published/123/launch-checklist"
      }
    )

    assert_equal <<~HTML.strip, html.to_s
      <meta name="description" content="Search-friendly description">
      <link rel="canonical" href="https://example.test/published/123/launch-checklist">
      <meta name="robots" content="index,follow">
      <meta property="og:type" content="article">
      <meta property="og:title" content="Social headline">
      <meta property="og:description" content="Social description">
      <meta property="og:url" content="https://example.test/published/123/launch-checklist">
      <meta name="twitter:card" content="summary">
      <meta name="twitter:title" content="Social headline">
      <meta name="twitter:description" content="Social description">
    HTML
  end

  def test_seo_head_tags_fills_core_layout_slots_and_omits_layout_owned_tags
    view = ViewContext.new
    html = view.seo_head_tags(
      title: "Help",
      description: "Find an answer.",
      canonical_url: "/help",
      social_image_url: "/card.png"
    )

    assert_equal "Help", view.content_for(:document_title)
    assert_equal "Find an answer.", view.content_for(:seo_description)
    assert_equal "Help", view.content_for(:og_title)
    assert_equal "Find an answer.", view.content_for(:og_description)
    assert_equal "website", view.content_for(:og_type)
    assert_equal "https://example.test/help", view.content_for(:og_url)

    refute_includes html, 'name="description"'
    refute_includes html, 'property="og:title"'
    refute_includes html, 'property="og:description"'
    refute_includes html, 'property="og:type"'
    refute_includes html, 'property="og:url"'
    refute_includes html, 'property="og:site_name"'
    assert_includes html, '<link rel="canonical" href="https://example.test/help">'
    assert_includes html, '<meta name="robots" content="index,follow">'
    assert_includes html, '<meta property="og:image" content="https://example.test/card.png">'
    assert_includes html, '<meta name="twitter:card" content="summary_large_image">'
    assert_includes html, '<meta name="twitter:title" content="Help">'
  end

  def test_core_layout_slots_produce_each_seo_tag_once
    view = ViewContext.new
    extra_head = view.seo_head_tags(
      title: "Help",
      social_title: "Help centre",
      description: "Find an answer.",
      social_description: "Short answers.",
      canonical_url: "/help",
      public_url: "/help",
      og_type: "website"
    )
    page = render_core_default_layout(view, extra_head)

    assert_equal 1, page.scan("<title>").size
    assert_equal 1, page.scan('name="description"').size
    assert_equal 1, page.scan('property="og:title"').size
    assert_equal 1, page.scan('property="og:description"').size
    assert_equal 1, page.scan('property="og:type"').size
    assert_equal 1, page.scan('property="og:url"').size
    assert_equal 1, page.scan('property="og:site_name"').size
    assert_equal 1, page.scan('rel="canonical"').size
    assert_includes page, "<title>Help</title>"
    assert_includes page, '<meta name="description" content="Find an answer.">'
    assert_includes page, '<meta property="og:title" content="Help centre">'
    assert_includes page, '<meta property="og:description" content="Short answers.">'
    assert_includes page, '<meta property="og:type" content="website">'
    assert_includes page, '<meta property="og:url" content="https://example.test/help">'
    assert_includes page, '<link rel="canonical" href="https://example.test/help">'
  end

  def test_standalone_mode_emits_the_full_tag_set
    view = ViewContext.new
    html = view.seo_head_tags(
      title: "Help",
      description: "Find an answer.",
      canonical_url: "https://example.test/help",
      site_name: "Studio",
      layout_slots: false
    )

    assert_nil view.content_for(:document_title)
    assert_includes html, '<meta name="description" content="Find an answer.">'
    assert_includes html, '<meta property="og:type" content="website">'
    assert_includes html, '<meta property="og:site_name" content="Studio">'
    assert_includes html, '<meta property="og:title" content="Help">'
    assert_includes html, '<meta property="og:description" content="Find an answer.">'
    assert_includes html, '<meta property="og:url" content="https://example.test/help">'
  end

  def test_standalone_true_matches_layout_slots_false
    view = ViewContext.new
    html = view.seo_head_tags(title: "Help", description: "Find an answer.", standalone: true)

    assert_nil view.content_for(:og_title)
    assert_includes html, '<meta property="og:title" content="Help">'
    assert_includes html, '<meta name="description" content="Find an answer.">'
  end

  def test_relative_urls_become_absolute_with_the_request_base_url
    view = ViewContext.new
    html = view.seo_head_tags(
      title: "Help",
      canonical_url: "/help",
      public_url: "/help",
      social_image_url: "/card.png",
      layout_slots: false
    )

    assert_includes html, '<link rel="canonical" href="https://example.test/help">'
    assert_includes html, '<meta property="og:url" content="https://example.test/help">'
    assert_includes html, '<meta property="og:image" content="https://example.test/card.png">'
  end

  def test_config_site_name_and_default_social_image_fill_blank_static_fields
    RecordingStudioPublishable.configuration.site_name = "Studio"
    RecordingStudioPublishable.configuration.default_social_image = "/studio-card.png"
    view = ViewContext.new

    html = view.seo_head_tags(title: "Help", layout_slots: false)

    assert_equal "Studio", property_content(html, "og:site_name")
    assert_equal "https://example.test/studio-card.png", property_content(html, "og:image")
    refute_includes html, "og:image:width"
    refute_includes html, "og:image:height"
    assert_equal "summary_large_image", tag_content(html, "twitter:card")
  end

  def test_explicit_social_image_uses_default_dimensions_unless_overridden
    view = ViewContext.new
    html = view.seo_head_tags(
      title: "Help",
      social_image_url: "https://cdn.example/card.png",
      layout_slots: false
    )

    assert_equal "1200", property_content(html, "og:image:width")
    assert_equal "630", property_content(html, "og:image:height")

    html = view.seo_head_tags(
      title: "Help",
      social_image_url: "https://cdn.example/card.png",
      social_image_width: 800,
      social_image_height: 418,
      layout_slots: false
    )

    assert_equal "800", property_content(html, "og:image:width")
    assert_equal "418", property_content(html, "og:image:height")
  end

  def test_og_type_defaults_to_website_for_static_pages
    view = ViewContext.new
    html = view.seo_head_tags(title: "Help", layout_slots: false)

    assert_equal "website", property_content(html, "og:type")
    assert_equal "website", view.tap { |ctx| ctx.seo_head_tags(title: "Help") }.content_for(:og_type)
  end

  def test_default_robots_matches_publishable_default_robots
    assert_equal "index,follow", RecordingStudioPublishable::HeadTags::DEFAULT_ROBOTS
  end

  def test_robots_false_omits_the_robots_tag
    view = ViewContext.new
    html = view.seo_head_tags(title: "Help", robots: false, layout_slots: false)

    refute_includes html, 'name="robots"'
  end

  def test_json_ld_escapes_script_breakouts
    view = ViewContext.new
    html = view.seo_head_tags(
      title: "Help",
      json_ld: { "@type" => "WebPage", "name" => "</script><script>alert(1)</script>" },
      layout_slots: false
    )

    assert_includes html, '<script type="application/ld+json">'
    refute_includes html, "</script><script>alert(1)</script>"
    assert_includes html, '\u003c/script\u003e'
    assert_equal 1, html.scan("</script>").size
  end

  def test_json_ld_accepts_an_array_or_a_json_string
    view = ViewContext.new
    array_html = view.seo_head_tags(
      title: "Help",
      json_ld: [{ "@type" => "WebPage", "name" => "Help" }],
      layout_slots: false
    )
    string_html = view.seo_head_tags(
      title: "Help",
      json_ld: '{"@type":"WebPage","name":"Help"}',
      layout_slots: false
    )

    assert_includes array_html, '"@type":"WebPage"'
    assert_includes string_html, '{"@type":"WebPage","name":"Help"}'
  end

  def test_existing_layout_slots_are_left_in_place
    view = ViewContext.new
    view.content_for(:document_title, "Already set")
    view.seo_head_tags(title: "Help", description: "Find an answer.")

    assert_equal "Already set", view.content_for(:document_title)
    assert_equal "Find an answer.", view.content_for(:seo_description)
  end

  private

  def render_core_default_layout(view, extra_head)
    document_title = view.content_for(:document_title)
    og_title = view.content_for(:og_title)
    seo_description = view.content_for(:seo_description)
    og_description = view.content_for(:og_description)
    og_type = view.content_for(:og_type)
    og_url = view.content_for(:og_url)

    [
      "<title>#{document_title}</title>",
      extra_head.to_s,
      seo_description.presence && %(<meta name="description" content="#{seo_description}">),
      og_description.presence && %(<meta property="og:description" content="#{og_description}">),
      %(<meta property="og:title" content="#{og_title}">),
      %(<meta property="og:type" content="#{og_type}">),
      %(<meta property="og:url" content="#{og_url}">),
      %(<meta property="og:site_name" content="Studio">)
    ].compact.join("\n")
  end

  def tag_content(html, name)
    CGI.unescapeHTML(html.to_s[/meta name="#{name}" content="([^"]*)"/, 1].to_s)
  end

  def property_content(html, property)
    CGI.unescapeHTML(html.to_s[/meta property="#{property}" content="([^"]*)"/, 1].to_s)
  end
end
