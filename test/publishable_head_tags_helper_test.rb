# frozen_string_literal: true

require "test_helper"
require "action_view"
require "cgi"
require_relative "../app/helpers/recording_studio_publishable/application_helper"

class PublishableHeadTagsHelperTest < Minitest::Test
  def setup
    config = RecordingStudioPublishable.configuration
    @previous_site_name = config.site_name
    @previous_social_image = config.default_social_image
    config.site_name = nil
    config.default_social_image = nil
    @capabilities = (RecordingStudio.configuration.instance_variable_get(:@capabilities) || {}).transform_values(&:dup)
    @capability_options = (RecordingStudio.configuration.instance_variable_get(:@capability_options) || {}).dup
  end

  def teardown
    config = RecordingStudioPublishable.configuration
    config.site_name = @previous_site_name
    config.default_social_image = @previous_social_image
    RecordingStudio.configuration.instance_variable_set(:@capabilities, @capabilities)
    RecordingStudio.configuration.instance_variable_set(:@capability_options, @capability_options)
  end

  ViewContext = Struct.new(:request) do
    include ActionView::Helpers::TagHelper
    include ActionView::Helpers::OutputSafetyHelper
    include RecordingStudioPublishable::ApplicationHelper
  end

  class LayoutView
    include ActionView::Helpers::TagHelper
    include ActionView::Helpers::OutputSafetyHelper
    include RecordingStudioPublishable::HeadTagsHelper

    attr_reader :request

    def initialize
      @request = Struct.new(:base_url).new("https://example.test")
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

  Publishable = Struct.new(:seo_title, :seo_description, :canonical_url, :social_title, :social_description, :slug,
                           :meta_robots) do
    def currently_published?
      true
    end

    def robots_value
      meta_robots.to_s.strip.presence || "index,follow"
    end
  end

  PublishableRecording = Struct.new(:id, :recordable, :parent_recording)
  ParentRecording = Struct.new(:recordable_type, :recordable)
  SocialPublishable = Struct.new(:seo_title, :seo_description, :canonical_url, :social_title, :social_description, :slug,
                                 :social_image_attachment_recording, :meta_robots) do
    def currently_published?
      true
    end

    def robots_value
      meta_robots.to_s.strip.presence || "index,follow"
    end

    def social_image_attached?
      social_image_attachment_recording.present?
    end
  end

  def test_publishable_head_tags_renders_title_description_and_canonical_fallbacks
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new(
      "SEO headline",
      "Search-friendly description",
      nil,
      "Social headline",
      "Social description",
      "launch-checklist"
    )
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: parent_recordable
    )

    refute_includes html, "<title>"
    assert_equal "SEO headline", view.publishable_document_title(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: parent_recordable
    )
    assert_includes html, '<meta name="description" content="Search-friendly description">'
    assert_includes html, '<link rel="canonical" href="https://example.test/published/123/launch-checklist">'
    assert_includes html, '<meta name="robots" content="index,follow">'
    assert_includes html, '<meta property="og:title" content="Social headline">'
    assert_includes html, '<meta property="og:description" content="Social description">'
    assert_includes html, '<meta property="og:url" content="https://example.test/published/123/launch-checklist">'
    assert_includes html, '<meta name="twitter:card" content="summary">'
    assert_includes html, '<meta name="twitter:title" content="Social headline">'
    assert_includes html, '<meta name="twitter:description" content="Social description">'
  end

  def test_publishable_head_tags_does_not_accept_title
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new("SEO headline", "Search-friendly description", nil, nil, nil, "launch-checklist")
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    error = assert_raises(ArgumentError) do
      view.publishable_head_tags(
        publishable_recording: publishable_recording,
        publishable: publishable,
        title: "ignored"
      )
    end

    assert_match(/unknown keyword: :title/, error.message)
  end

  def test_publishable_head_tags_returns_blank_for_unpublished_records
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new("SEO headline", "Search-friendly description", nil, nil, nil, "launch-checklist")
    publishable.define_singleton_method(:currently_published?) { false }
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    html = view.publishable_head_tags(publishable_recording: publishable_recording, publishable: publishable)

    assert_equal "", html.to_s
  end

  def test_publishable_head_tags_renders_social_image_dimensions_when_image_url_present
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new("SEO headline", "Search-friendly description", nil, "Social headline", "Social description",
                                  "launch-checklist")
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable,
      social_image_url: "https://example.test/images/social-card.jpg"
    )

    assert_includes html, '<meta property="og:image" content="https://example.test/images/social-card.jpg">'
    assert_includes html, '<meta property="og:image:width" content="1200">'
    assert_includes html, '<meta property="og:image:height" content="630">'
    assert_includes html, '<meta name="twitter:card" content="summary_large_image">'
    assert_includes html, '<meta name="twitter:image" content="https://example.test/images/social-card.jpg">'
  end

  def test_publishable_head_tags_resolves_social_image_url_from_attachment_preview
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    attachment_recording = Struct.new(:id).new("attachment-123")
    publishable = SocialPublishable.new("SEO headline", "Search-friendly description", nil, "Social headline",
                                        "Social description", "launch-checklist", attachment_recording)
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    routes = Object.new
    routes.define_singleton_method(:attachment_preview_file_path) do |_recording, variant_name:|
      "/attachments/social-card-#{variant_name}.jpg"
    end
    view.define_singleton_method(:recording_studio_attachable) { routes }

    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable
    )

    assert_includes html, '<meta property="og:image" content="https://example.test/attachments/social-card-social_share.jpg">'
    assert_includes html, '<meta property="og:image:width" content="1200">'
    assert_includes html, '<meta property="og:image:height" content="630">'
    assert_includes html, '<meta name="twitter:image" content="https://example.test/attachments/social-card-social_share.jpg">'
  end

  def test_publishable_head_tags_omits_seo_tags_when_seo_capability_is_disabled
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new(
      "SEO headline",
      "Search-friendly description",
      "https://example.test/custom-canonical",
      "Social headline",
      "Social description",
      "launch-checklist"
    )
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    config = Object.new
    config.define_singleton_method(:seo_enabled_for) { |_recordable_type| false }

    html = RecordingStudioPublishable.stub(:configuration, config) do
      view.publishable_head_tags(
        publishable_recording: publishable_recording,
        publishable: publishable,
        parent_recordable: parent_recordable
      )
    end

    refute_includes html, "<title>"
    refute_includes html, '<meta name="description"'
    refute_includes html, '<link rel="canonical"'
    assert_includes html, '<meta name="robots" content="index,follow">'
    assert_includes html, '<meta property="og:title" content="Social headline">'
    assert_includes html, '<meta property="og:description" content="Social description">'
    assert_includes html, '<meta name="twitter:title" content="Social headline">'
  end

  def test_publishable_head_tags_uses_canonical_override_and_emits_noindex_robots
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Article", parent_recordable)
    publishable = Publishable.new(
      "SEO headline",
      "Search-friendly description",
      "https://example.test/original",
      "Social headline",
      "Social description",
      "launch-checklist",
      "noindex,follow"
    )
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: parent_recordable
    )

    refute_includes html, "<title>"
    assert_includes html, '<link rel="canonical" href="https://example.test/original">'
    assert_includes html, '<meta name="robots" content="noindex,follow">'
    refute_includes html, '<link rel="canonical" href="https://example.test/published/123/launch-checklist">'
  end

  def test_publishable_head_tags_emits_only_noindex_in_preview
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new("SEO headline", "Search-friendly description", nil, "Social headline",
                                  "Social description", "launch-checklist")
    publishable.define_singleton_method(:currently_published?) { false }
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))
    view.define_singleton_method(:publishable_preview?) { true }

    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: parent_recordable
    )

    assert_equal '<meta name="robots" content="noindex,nofollow">', html
    refute_includes html, 'property="og:title"'
    refute_includes html, '<link rel="canonical"'
    assert_equal "SEO headline", view.publishable_document_title(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: parent_recordable
    )
  end

  def test_layout_slots_fill_core_slots_and_emit_each_tag_once
    view = LayoutView.new
    recording, publishable, parent_recordable = published_page
    html = view.publishable_head_tags(
      publishable_recording: recording,
      publishable: publishable,
      parent_recordable: parent_recordable,
      social_image_url: "https://example.test/card.png",
      layout_slots: true
    )
    page = render_core_default_layout(view, html)

    assert_equal "SEO headline", view.content_for(:document_title)
    assert_equal "Search-friendly description", view.content_for(:seo_description)
    assert_equal "Social headline", view.content_for(:og_title)
    assert_equal "Social description", view.content_for(:og_description)
    assert_equal "article", view.content_for(:og_type)
    assert_equal "https://example.test/published/123/launch-checklist", view.content_for(:og_url)
    refute_includes html, "<title>"
    refute_includes html, 'name="description"'
    refute_includes html, 'property="og:title"'
    refute_includes html, 'property="og:description"'
    refute_includes html, 'property="og:type"'
    refute_includes html, 'property="og:url"'
    refute_includes html, 'property="og:site_name"'
    assert_includes html, '<link rel="canonical" href="https://example.test/published/123/launch-checklist">'
    assert_includes html, '<meta name="robots" content="index,follow">'
    assert_includes html, '<meta property="og:image" content="https://example.test/card.png">'
    assert_includes html, '<meta property="og:image:width" content="1200">'
    assert_includes html, '<meta property="og:image:height" content="630">'
    assert_includes html, '<meta name="twitter:title" content="Social headline">'
    assert_equal 1, page.scan("<title>").size
    assert_equal 1, page.scan('name="description"').size
    assert_equal 1, page.scan('property="og:title"').size
    assert_equal 1, page.scan('property="og:description"').size
    assert_equal 1, page.scan('property="og:type"').size
    assert_equal 1, page.scan('property="og:url"').size
    assert_equal 1, page.scan('property="og:site_name"').size
    assert_equal 1, page.scan('rel="canonical"').size
    assert_equal 1, page.scan('property="og:image"').size
  end

  def test_layout_slots_keep_an_existing_slot
    view = LayoutView.new
    view.content_for(:document_title, "Already set")
    view.content_for(:og_title, "Card title")
    recording, publishable, parent_recordable = published_page

    view.publishable_head_tags(
      publishable_recording: recording,
      publishable: publishable,
      parent_recordable: parent_recordable,
      layout_slots: true
    )

    assert_equal "Already set", view.content_for(:document_title)
    assert_equal "Card title", view.content_for(:og_title)
    assert_equal "Search-friendly description", view.content_for(:seo_description)
    assert_equal "article", view.content_for(:og_type)
  end

  def test_layout_slots_skip_seo_description_and_canonical_when_seo_is_disabled
    view = LayoutView.new
    recording, publishable, parent_recordable = published_page
    config = Object.new
    config.define_singleton_method(:seo_enabled_for) { |_recordable_type| false }

    html = RecordingStudioPublishable.stub(:configuration, config) do
      view.publishable_head_tags(
        publishable_recording: recording,
        publishable: publishable,
        parent_recordable: parent_recordable,
        layout_slots: true
      )
    end

    assert_nil view.content_for(:seo_description)
    refute_includes html, "canonical"
    assert_equal "SEO headline", view.content_for(:document_title)
    assert_equal "Social headline", view.content_for(:og_title)
    assert_equal "article", view.content_for(:og_type)
    assert_includes html, '<meta name="robots" content="index,follow">'
    assert_includes html, '<meta name="twitter:title" content="Social headline">'
  end

  def test_layout_slots_preview_sets_document_title_and_returns_noindex
    view = LayoutView.new
    recording, publishable, parent_recordable = published_page
    publishable.define_singleton_method(:currently_published?) { false }
    view.define_singleton_method(:publishable_preview?) { true }

    html = view.publishable_head_tags(
      publishable_recording: recording,
      publishable: publishable,
      parent_recordable: parent_recordable,
      layout_slots: true
    )

    assert_equal '<meta name="robots" content="noindex,nofollow">', html
    assert_equal "SEO headline", view.content_for(:document_title)
    assert_nil view.content_for(:seo_description)
    assert_nil view.content_for(:og_title)
    assert_nil view.content_for(:og_url)
    refute_includes html, "canonical"
    refute_includes html, 'property="og:title"'

    view.content_for(:document_title, "Kept title")
    view.publishable_head_tags(
      publishable_recording: recording,
      publishable: publishable,
      parent_recordable: parent_recordable,
      layout_slots: true
    )

    assert_equal "Kept title", view.content_for(:document_title)
  end

  def test_layout_slots_false_leaves_slots_empty_and_emits_the_full_tag_set
    view = LayoutView.new
    recording, publishable, parent_recordable = published_page
    html = view.publishable_head_tags(
      publishable_recording: recording,
      publishable: publishable,
      parent_recordable: parent_recordable
    )

    assert_nil view.content_for(:document_title)
    assert_nil view.content_for(:seo_description)
    assert_nil view.content_for(:og_title)
    assert_nil view.content_for(:og_description)
    assert_nil view.content_for(:og_type)
    assert_nil view.content_for(:og_url)
    assert_includes html, '<meta name="description" content="Search-friendly description">'
    assert_includes html, '<meta property="og:type" content="article">'
    assert_includes html, '<meta property="og:title" content="Social headline">'
    assert_includes html, '<meta property="og:description" content="Social description">'
    assert_includes html, '<meta property="og:url" content="https://example.test/published/123/launch-checklist">'
    assert_includes html, '<link rel="canonical" href="https://example.test/published/123/launch-checklist">'
  end

  def test_layout_slots_true_stays_blank_for_an_unpublished_page
    view = LayoutView.new
    recording, publishable, parent_recordable = published_page
    publishable.define_singleton_method(:currently_published?) { false }

    html = view.publishable_head_tags(
      publishable_recording: recording,
      publishable: publishable,
      parent_recordable: parent_recordable,
      layout_slots: true
    )

    assert_equal "", html.to_s
    assert_nil view.content_for(:document_title)
    assert_nil view.content_for(:og_title)
  end

  def test_application_helper_exposes_head_helpers_and_image_constants
    helpers = RecordingStudioPublishable::ApplicationHelper

    assert_includes helpers.instance_methods, :publishable_head_tags
    assert_includes helpers.instance_methods, :publishable_document_title
    assert_equal 1200, helpers::DEFAULT_SOCIAL_IMAGE_WIDTH
    assert_equal 630, helpers::DEFAULT_SOCIAL_IMAGE_HEIGHT
    assert_equal :social_share, helpers::DEFAULT_SOCIAL_IMAGE_VARIANT
  end

  def test_meta_description_prefers_the_argument_then_seo_then_the_recordable
    recordable, calls = recordable_describing("From the article")
    publishable = live_publishable(seo_description: "Saved search line", social_description: "Saved card line")

    html, recording = render_head(publishable: publishable, recordable: recordable, description: "Argument line")

    assert_equal "Argument line", tag_content(html, "description")
    assert_equal "Saved card line", property_content(html, "og:description")
    assert_equal "Saved card line", RecordingStudioPublishable::SharePreview.for(recording).description
    assert_equal 0, calls.call

    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_equal "Saved search line", tag_content(html, "description")
    assert_equal "Saved card line", property_content(html, "og:description")
    assert_equal "Saved card line", RecordingStudioPublishable::SharePreview.for(recording).description
    assert_equal 0, calls.call
  end

  def test_meta_description_uses_the_recordable_when_seo_description_is_blank
    recordable, calls = recordable_describing("From the article")
    publishable = live_publishable(seo_description: "  ", social_description: nil)

    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_equal "From the article", tag_content(html, "description")
    assert_equal "From the article", property_content(html, "og:description")
    assert_equal "From the article", tag_content(html, "twitter:description")
    assert_equal "From the article", RecordingStudioPublishable::SharePreview.for(recording).description
    assert_operator calls.call, :>=, 1
  end

  def test_social_description_prefers_the_argument_then_social_then_seo_then_the_recordable
    recordable, = recordable_describing("From the article")
    publishable = live_publishable(seo_description: "Saved search line", social_description: "Saved card line")

    html, recording = render_head(
      publishable: publishable,
      recordable: recordable,
      social_description: "Argument card"
    )

    assert_equal "Argument card", property_content(html, "og:description")
    assert_equal "Argument card", tag_content(html, "twitter:description")
    assert_equal "Saved card line", RecordingStudioPublishable::SharePreview.for(recording).description

    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_social_description html, recording, "Saved card line"

    publishable = live_publishable(seo_description: "Saved search line", social_description: "")
    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_equal "Saved search line", tag_content(html, "description")
    assert_social_description html, recording, "Saved search line"

    publishable = live_publishable(seo_description: nil, social_description: nil)
    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_equal "From the article", tag_content(html, "description")
    assert_social_description html, recording, "From the article"
  end

  def test_meta_description_stays_off_when_seo_is_disabled_and_social_still_falls_through
    recordable, = recordable_describing("From the article")
    publishable = live_publishable(seo_description: "Saved search line", social_description: nil)
    disabled = Object.new
    disabled.define_singleton_method(:seo_enabled_for) { |_recordable_type| false }

    html, recording = RecordingStudioPublishable.stub(:configuration, disabled) do
      render_head(publishable: publishable, recordable: recordable, description: "Argument line")
    end

    refute_includes html, 'name="description"'
    assert_social_description html, recording, "Saved search line"
    refute_includes html, "From the article"
    refute_includes html, "Argument line"
  end

  def test_publishable_description_strips_html_and_squishes_whitespace
    recordable, = recordable_describing("<p>Hello <strong>there</strong></p>\n\n<script>nope</script>")
    publishable = live_publishable

    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_equal "Hello there", tag_content(html, "description")
    refute_includes tag_content(html, "description"), "nope"
    assert_social_description html, recording, "Hello there"
  end

  def test_publishable_description_truncates_on_a_word_boundary
    plain = (["alpha"] * 40).join(" ")
    recordable, = recordable_describing("<p>#{plain}</p>")
    publishable = live_publishable

    html, = render_head(publishable: publishable, recordable: recordable)
    text = tag_content(html, "description")

    assert_operator text.length, :<=, 160
    assert_operator text.length, :>=, 160 - "alpha".length
    assert plain.start_with?(text)
    assert_equal " ", plain[text.length]
    assert text.end_with?("alpha")
    refute_includes text, "<p>"
  end

  def test_publishable_description_cuts_a_long_word_at_160_characters
    recordable, = recordable_describing("b" * 180)
    publishable = live_publishable

    html, = render_head(publishable: publishable, recordable: recordable)

    assert_equal "b" * 160, tag_content(html, "description")
  end

  def test_a_short_publishable_description_is_kept_whole
    recordable, = recordable_describing("  A short line.  ")
    publishable = live_publishable

    html, = render_head(publishable: publishable, recordable: recordable)

    assert_equal "A short line.", tag_content(html, "description")
  end

  def test_blank_publishable_description_emits_no_description
    ["", "   ", nil, "<p> </p>", "<br>"].each do |blank|
      recordable, = recordable_describing(blank)
      publishable = live_publishable
      html, recording = render_head(publishable: publishable, recordable: recordable)

      refute_includes html.to_s, 'name="description"', blank.inspect
      refute_includes html.to_s, "og:description", blank.inspect
      refute_includes html.to_s, "twitter:description", blank.inspect
      assert_equal "", RecordingStudioPublishable::SharePreview.for(recording).description
    end
  end

  def test_raising_publishable_description_emits_no_description
    recordable, calls = recordable_describing(-> { raise "body that must stay private" })
    publishable = live_publishable

    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_operator calls.call, :>=, 1
    refute_includes html.to_s, "body that must stay private"
    refute_includes html.to_s, 'name="description"'
    refute_includes html.to_s, "og:description"
    assert_equal "", RecordingStudioPublishable::SharePreview.for(recording).description
  end

  def test_head_tags_do_not_read_publishable_description_for_draft_scheduled_or_unpublished
    %w[draft scheduled unpublished].each do |status|
      recordable, calls = recordable_describing("SECRET #{status}")
      publishable = live_publishable(seo_description: "Saved search line", social_description: "Saved card line")
      publishable.define_singleton_method(:currently_published?) { false }
      publishable.define_singleton_method(:status) { status }

      html, = render_head(publishable: publishable, recordable: recordable)

      assert_equal "", html.to_s, status
      assert_equal 0, calls.call, status
      refute_includes html.to_s, "SECRET #{status}"
    end
  end

  def test_preview_emits_only_robots_and_does_not_read_publishable_description
    recordable, calls = recordable_describing("SECRET preview")
    publishable = live_publishable(seo_description: "Saved search line", social_description: "Saved card line")

    html, = render_head(publishable: publishable, recordable: recordable, preview: true)

    assert_equal '<meta name="robots" content="noindex,nofollow">', html
    assert_equal 0, calls.call
    refute_includes html, "SECRET preview"
    refute_includes html, "Saved search line"
    refute_includes html, "Saved card line"
    refute_includes html, 'name="description"'
    refute_includes html, "og:description"
    refute_includes html, "twitter:description"
  end

  def test_publishable_public_url_prefixes_a_relative_path_and_keeps_absolute_and_blank
    publishable = Publishable.new("SEO headline", nil, nil, nil, nil, "launch")
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))
    relative = public_url_view(view, publishable, "/kits/launch")
    absolute = public_url_view(view, publishable, "https://press.example/kits/launch")
    missing = public_url_view(view, publishable, nil)
    empty = public_url_view(view, publishable, "")

    assert_equal "https://example.test/kits/launch", relative
    assert_equal "https://press.example/kits/launch", absolute
    assert_nil missing
    assert_equal "", empty
  end

  def test_head_tags_do_not_repeat_the_host_when_the_public_url_is_absolute
    parent_recordable = Struct.new(:title).new("Launch Kit")
    parent_recordable.define_singleton_method(:published_url) { "https://press.example/kits/launch" }
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new("SEO headline", "Search-friendly description", nil, nil, nil, "launch")
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))

    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: parent_recordable
    )

    assert_includes html, '<link rel="canonical" href="https://press.example/kits/launch">'
    assert_includes html, '<meta property="og:url" content="https://press.example/kits/launch">'
    refute_includes html, "example.test"
  end

  def test_recordable_without_publishable_description_keeps_existing_head_tags
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = live_publishable(
      seo_description: "Search-friendly description",
      social_description: "Social description"
    )

    html, recording = render_head(publishable: publishable, recordable: recordable)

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
    assert_equal "Social description", RecordingStudioPublishable::SharePreview.for(recording).description
    refute recordable.respond_to?(:publishable_description)

    publishable = live_publishable(seo_description: nil, social_description: nil, social_title: nil)
    html, recording = render_head(publishable: publishable, recordable: recordable)

    refute_includes html, 'name="description"'
    refute_includes html, "og:description"
    refute_includes html, "twitter:description"
    assert_includes html, '<meta property="og:title" content="SEO headline">'
    assert_includes html, '<meta name="twitter:title" content="SEO headline">'
    assert_equal "SEO headline", RecordingStudioPublishable::SharePreview.for(recording).title
    assert_equal "", RecordingStudioPublishable::SharePreview.for(recording).description
  end

  def test_open_graph_title_uses_the_recordable_title_when_saved_titles_are_blank
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = live_publishable(seo_title: nil, seo_description: nil, social_description: nil, social_title: nil)

    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_includes html, '<meta property="og:title" content="Launch Checklist">'
    assert_includes html, '<meta name="twitter:title" content="Launch Checklist">'
    assert_equal "Launch Checklist", document_title(publishable, recordable)
    assert_equal "Launch Checklist", RecordingStudioPublishable::SharePreview.for(recording).title
  end

  def test_static_defaults_fill_blank_fields_on_a_live_page
    install_defaults("SeoDefaultStatic", {
                       title: "Default title",
                       description: "<p>Default <strong>description</strong></p><script>secret</script>",
                       image: "https://cdn.example/card.png",
                       site_name: "Notes"
                     })
    recordable, calls = recordable_describing("From the article")
    publishable = blank_publishable

    html, recording = render_head(publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultStatic")
    preview = RecordingStudioPublishable::SharePreview.for(recording)

    assert_equal "Default title", document_title(publishable, recordable, "SeoDefaultStatic")
    assert_equal "Default description", tag_content(html, "description")
    refute_includes tag_content(html, "description"), "secret"
    assert_social_description html, recording, "Default description"
    assert_equal "Default title", property_content(html, "og:title")
    assert_equal "Default title", tag_content(html, "twitter:title")
    assert_equal "Notes", property_content(html, "og:site_name")
    assert_equal "https://cdn.example/card.png", property_content(html, "og:image")
    assert_equal "https://cdn.example/card.png", tag_content(html, "twitter:image")
    assert_equal "summary_large_image", tag_content(html, "twitter:card")
    refute_includes html, "og:image:width"
    refute_includes html, "og:image:height"
    assert_equal "Default title", preview.title
    assert_equal "Default description", preview.description
    assert_equal "https://cdn.example/card.png", preview.image
    assert_equal 0, calls.call
  end

  def test_callable_defaults_receive_the_parent_recording
    seen = nil
    calls = 0
    title = lambda do |recording|
      calls += 1
      seen = recording
      "Callable title"
    end
    install_defaults("SeoDefaultCallable", {
                       title: title,
                       description: ->(recording) { "About #{recording.recordable_type}" },
                       image: ->(recording:) { "https://cdn.example/#{recording.recordable_type}.png" },
                       site_name: -> { "Callable site" }
                     })
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = blank_publishable

    html, = render_head(publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultCallable")

    assert_operator calls, :>=, 1
    assert_equal "SeoDefaultCallable", seen.recordable_type
    assert_equal "Callable title", property_content(html, "og:title")
    assert_equal "About SeoDefaultCallable", tag_content(html, "description")
    assert_equal "https://cdn.example/SeoDefaultCallable.png", property_content(html, "og:image")
    assert_equal "Callable site", property_content(html, "og:site_name")
  end

  def test_saved_fields_and_an_attached_image_override_defaults
    calls = 0
    secret = lambda do |*|
      calls += 1
      "SECRET DEFAULT"
    end
    install_defaults("SeoDefaultOverride", {
                       title: secret, description: secret, image: secret, site_name: "Notes"
                     })
    recordable = Struct.new(:title).new("Launch Checklist")
    attachment = Struct.new(:id).new("attachment-123")
    publishable = SocialPublishable.new(
      "Saved title", "Saved search line", nil, "Saved social", "Saved card line", "launch-checklist", attachment
    )
    publishable_recording = PublishableRecording.new("123", publishable, ParentRecording.new("SeoDefaultOverride", recordable))
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))
    routes = Object.new
    routes.define_singleton_method(:attachment_preview_file_path) { |_recording, variant_name:| "/attachments/#{variant_name}.jpg" }
    view.define_singleton_method(:recording_studio_attachable) { routes }

    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: recordable
    )

    assert_equal 0, calls
    assert_equal "Saved title", document_title(publishable, recordable, "SeoDefaultOverride")
    assert_equal "Saved social", property_content(html, "og:title")
    assert_equal "Saved search line", tag_content(html, "description")
    assert_equal "Saved card line", property_content(html, "og:description")
    assert_includes html, "og:image:width"
    assert_includes html, "/attachments/social_share.jpg"
    refute_includes html, "SECRET DEFAULT"
  end

  def test_clearing_saved_fields_falls_back_to_defaults
    install_defaults("SeoDefaultCleared", {
                       title: "Default title",
                       description: "Default description",
                       image: "https://cdn.example/card.png",
                       site_name: "Notes"
                     })
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = live_publishable(
      seo_title: "  ",
      seo_description: "",
      social_title: "",
      social_description: "   "
    )

    html, recording = render_head(publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultCleared")

    assert_equal "Default title", document_title(publishable, recordable, "SeoDefaultCleared")
    assert_equal "Default title", property_content(html, "og:title")
    assert_equal "Default description", tag_content(html, "description")
    assert_equal "Default description", RecordingStudioPublishable::SharePreview.for(recording).description
    assert_equal "https://cdn.example/card.png", property_content(html, "og:image")
  end

  def test_keyword_arguments_override_saved_fields_and_defaults
    calls = 0
    install_defaults("SeoDefaultKeywords", {
                       title: lambda { |*|
                         calls += 1
                         "Default title"
                       },
                       description: lambda { |*|
                         calls += 1
                         "Default description"
                       },
                       image: lambda { |*|
                         calls += 1
                         "https://cdn.example/default.png"
                       }
                     })
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = blank_publishable

    html, = render_head(
      publishable: publishable,
      recordable: recordable,
      recordable_type: "SeoDefaultKeywords",
      description: "Argument line",
      social_title: "Argument social",
      social_description: "Argument card",
      social_image_url: "https://cdn.example/argument.png",
      social_image_width: 800,
      social_image_height: 418
    )

    assert_equal 0, calls
    assert_equal "Argument line", tag_content(html, "description")
    assert_equal "Argument social", property_content(html, "og:title")
    assert_equal "Argument card", property_content(html, "og:description")
    assert_equal "https://cdn.example/argument.png", property_content(html, "og:image")
    assert_equal "800", property_content(html, "og:image:width")
    assert_equal "418", property_content(html, "og:image:height")
  end

  def test_global_site_name_and_image_fill_a_type_without_defaults
    RecordingStudioPublishable.configuration.site_name = "Studio"
    RecordingStudioPublishable.configuration.default_social_image = "https://example.test/studio-card.png"
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = blank_publishable

    html, recording = render_head(publishable: publishable, recordable: recordable)

    assert_equal "Studio", property_content(html, "og:site_name")
    assert_equal "https://example.test/studio-card.png", property_content(html, "og:image")
    assert_equal "summary_large_image", tag_content(html, "twitter:card")
    refute_includes html, "og:image:width"
    assert_equal "https://example.test/studio-card.png", RecordingStudioPublishable::SharePreview.for(recording).image
  end

  def test_per_type_defaults_override_global_fallbacks
    calls = 0
    RecordingStudioPublishable.configuration.site_name = "Studio"
    RecordingStudioPublishable.configuration.default_social_image = lambda do |*|
      calls += 1
      "https://example.test/studio-card.png"
    end
    install_defaults("SeoDefaultBeatsGlobal", {
                       image: "https://cdn.example/typed.png",
                       site_name: "Notes"
                     })
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = blank_publishable

    html, = render_head(publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultBeatsGlobal")

    assert_equal 0, calls
    assert_equal "Notes", property_content(html, "og:site_name")
    assert_equal "https://cdn.example/typed.png", property_content(html, "og:image")
  end

  def test_a_blank_per_type_image_uses_the_global_image
    RecordingStudioPublishable.configuration.site_name = "Studio"
    RecordingStudioPublishable.configuration.default_social_image = "https://example.test/studio-card.png"
    install_defaults("SeoDefaultBlankImage", { image: ->(*) { "" }, site_name: nil })
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = blank_publishable

    html, = render_head(publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultBlankImage")

    assert_equal "Studio", property_content(html, "og:site_name")
    assert_equal "https://example.test/studio-card.png", property_content(html, "og:image")
  end

  def test_social_description_truncates_default_text_at_200_and_meta_at_160
    install_defaults("SeoDefaultLength", { description: "b" * 250 })
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = blank_publishable

    html, recording = render_head(publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultLength")

    assert_equal "b" * 160, tag_content(html, "description")
    assert_equal "b" * 200, property_content(html, "og:description")
    assert_equal "b" * 200, RecordingStudioPublishable::SharePreview.for(recording).description
  end

  def test_seo_disabled_skips_the_meta_description_and_keeps_the_social_default
    install_defaults("SeoDefaultSocialOnly", { description: "From the type", title: "Default title" })
    recordable, = recordable_describing("From the article")
    publishable = blank_publishable
    disabled = Object.new
    disabled.define_singleton_method(:seo_enabled_for) { |_recordable_type| false }

    html, recording = RecordingStudioPublishable.stub(:configuration, disabled) do
      render_head(publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultSocialOnly")
    end

    refute_includes html, 'name="description"'
    refute_includes html, "From the article"
    assert_social_description html, recording, "From the type"
    assert_equal "Default title", property_content(html, "og:title")
  end

  def test_unpublished_recordings_do_not_invoke_or_emit_defaults
    calls = 0
    secret = lambda do |*|
      calls += 1
      "SECRET DEFAULT"
    end
    install_defaults("SeoDefaultHidden", {
                       title: secret,
                       description: secret,
                       image: "https://secret.example/card.png",
                       site_name: "Secret site"
                     })
    recordable, = recordable_describing("From the article")

    %w[draft scheduled unpublished].each do |status|
      calls = 0
      publishable = blank_publishable
      publishable.define_singleton_method(:currently_published?) { false }
      publishable.define_singleton_method(:status) { status }

      html, recording = render_head(
        publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultHidden"
      )
      preview = RecordingStudioPublishable::SharePreview.for(recording)

      assert_equal "", html.to_s, status
      assert_equal 0, calls, status
      refute_includes preview.title, "SECRET", status
      refute_includes preview.description, "SECRET", status
      refute_includes preview.image, "secret", status
      assert_equal "Launch Checklist", preview.title, status
    end
  end

  def test_a_future_schedule_does_not_invoke_default_callables
    calls = 0
    install_defaults("SeoDefaultScheduled", {
                       title: lambda { |*|
                         calls += 1
                         "SECRET DEFAULT"
                       },
                       description: lambda { |*|
                         calls += 1
                         "SECRET DEFAULT"
                       },
                       image: lambda { |*|
                         calls += 1
                         "https://secret.example/card.png"
                       },
                       site_name: lambda { |*|
                         calls += 1
                         "Secret site"
                       }
                     })
    recordable, = recordable_describing("From the article")
    publishable = blank_publishable
    publishable.define_singleton_method(:scheduled_for_future?) { true }

    html, recording = render_head(
      publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultScheduled"
    )
    preview = RecordingStudioPublishable::SharePreview.for(recording)

    assert_equal 0, calls
    refute_includes html, "SECRET"
    refute_includes html, "secret.example"
    refute_includes preview.title, "SECRET"
    refute_includes preview.image, "secret"
    assert_equal "Launch Checklist", property_content(html, "og:title")
    assert_equal "From the article", property_content(html, "og:description")
  end

  def test_preview_does_not_invoke_default_callables
    calls = 0
    install_defaults("SeoDefaultPreview", {
                       title: lambda { |*|
                         calls += 1
                         "SECRET DEFAULT"
                       },
                       description: lambda { |*|
                         calls += 1
                         "SECRET DEFAULT"
                       },
                       image: lambda { |*|
                         calls += 1
                         "https://secret.example/card.png"
                       }
                     })
    recordable = Struct.new(:title).new("Launch Checklist")
    publishable = blank_publishable
    publishable.define_singleton_method(:currently_published?) { false }

    html, = render_head(
      publishable: publishable, recordable: recordable, recordable_type: "SeoDefaultPreview", preview: true
    )

    assert_equal '<meta name="robots" content="noindex,nofollow">', html
    assert_equal 0, calls
    assert_equal "Launch Checklist", document_title(publishable, recordable, "SeoDefaultPreview", preview: true)
  end

  private

  def live_publishable(seo_description: nil, social_description: nil, social_title: "Social headline",
                       seo_title: "SEO headline")
    Publishable.new(
      seo_title,
      seo_description,
      nil,
      social_title,
      social_description,
      "launch-checklist"
    )
  end

  def recordable_describing(text)
    calls = 0
    recordable = Object.new
    recordable.define_singleton_method(:title) { "Launch Checklist" }
    recordable.define_singleton_method(:publishable_description) do
      calls += 1
      text.respond_to?(:call) ? text.call : text
    end
    [recordable, -> { calls }]
  end

  def published_page
    parent_recordable = Struct.new(:title).new("Launch Checklist")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable = Publishable.new(
      "SEO headline",
      "Search-friendly description",
      nil,
      "Social headline",
      "Social description",
      "launch-checklist"
    )
    [PublishableRecording.new("123", publishable, parent_recording), publishable, parent_recordable]
  end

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

  def public_url_view(view, publishable, path)
    parent_recordable = Struct.new(:title).new("Launch Kit")
    parent_recording = ParentRecording.new("Folder", parent_recordable)
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    RecordingStudioPublishable::Routing.stub(:url_for, path) do
      view.send(
        :publishable_public_url,
        publishable_recording: publishable_recording,
        publishable: publishable
      )
    end
  end

  def render_head(publishable:, recordable:, preview: false, recordable_type: "Folder", **)
    parent_recording = ParentRecording.new(recordable_type, recordable)
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))
    view.define_singleton_method(:publishable_preview?) { true } if preview
    html = view.publishable_head_tags(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: recordable,
      **
    )
    recording = Struct.new(:current_publishable, :recordable, :recordable_type)
                      .new(publishable, recordable, recordable_type)
    [html, recording]
  end

  def tag_content(html, name)
    CGI.unescapeHTML(html.to_s[/meta name="#{name}" content="([^"]*)"/, 1].to_s)
  end

  def property_content(html, property)
    CGI.unescapeHTML(html.to_s[/meta property="#{property}" content="([^"]*)"/, 1].to_s)
  end

  def blank_publishable
    live_publishable(seo_title: nil, seo_description: nil, social_title: nil, social_description: nil)
  end

  def install_defaults(name, defaults)
    klass = Class.new { define_singleton_method(:name) { name } }
    klass.include(RecordingStudio::Capabilities::Publishable.to(defaults: defaults))
    klass
  end

  def document_title(publishable, recordable, recordable_type = "Folder", preview: false)
    parent_recording = ParentRecording.new(recordable_type, recordable)
    publishable_recording = PublishableRecording.new("123", publishable, parent_recording)
    view = ViewContext.new(Struct.new(:base_url).new("https://example.test"))
    view.define_singleton_method(:publishable_preview?) { true } if preview
    view.publishable_document_title(
      publishable_recording: publishable_recording,
      publishable: publishable,
      parent_recordable: recordable
    )
  end

  def assert_social_description(html, recording, expected)
    assert_equal expected, property_content(html, "og:description")
    assert_equal expected, tag_content(html, "twitter:description")
    assert_equal expected, RecordingStudioPublishable::SharePreview.for(recording).description
  end
end
