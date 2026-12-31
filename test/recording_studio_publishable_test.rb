# frozen_string_literal: true

require "test_helper"

class RecordingStudioPublishableTest < Minitest::Test
  def test_version_exists
    changelog = File.read(File.expand_path("../CHANGELOG.md", __dir__))

    upgrading = File.read(File.expand_path("../UPGRADING.md", __dir__))

    assert_equal "1.19.0", ::RecordingStudioPublishable::VERSION
    assert_includes upgrading, "## 1.19.0"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.19.0]"
    assert_includes changelog, "Bump to `1.19.0`."
    assert_includes changelog, "compare/v1.18.1...v1.19.0"
    assert_includes changelog, "recording_studio_cache` `~> 0.11`"
    assert_includes upgrading, "## 1.18.1"
    assert_includes changelog, "## [1.18.1]"
    assert_includes changelog, "Bump to `1.18.1`."
    assert_includes changelog, "compare/v1.18.0...v1.18.1"
    assert_includes changelog, "always renders in `I18n.default_locale`"
    assert_includes changelog, "purge the public edge cache"
    assert_includes changelog, "There is no opt-out"
    assert_includes upgrading, "purge the public edge cache"
    assert_includes upgrading, "There is no opt-out"
    assert_includes upgrading, "## 1.18.0"
    assert_includes changelog, "## [1.18.0]"
    assert_includes changelog, "Bump to `1.18.0`."
    assert_includes changelog, "compare/v1.17.2...v1.18.0"
    assert_includes changelog, "recording_studio_cache` `~> 0.10`"
    assert_includes changelog, "batch-aware adapter"
    assert_includes upgrading, "batch-aware"
    assert_includes upgrading, "scope: :root"
    assert_includes upgrading, "## 1.17.2"
    assert_includes changelog, "## [1.17.2]"
    assert_includes changelog, "Bump to `1.17.2`."
    assert_includes changelog, "compare/v1.17.1...v1.17.2"
    assert_includes changelog, "anonymous published HTML shell always renders"
    assert_includes changelog, "should run `rebuild_saved_html!` after upgrading"
    assert_includes upgrading, "should run `rebuild_saved_html!` after upgrading"
    assert_includes upgrading, "## 1.17.1"
    assert_includes changelog, "## [1.17.1]"
    assert_includes changelog, "Bump to `1.17.1`."
    assert_includes changelog, "compare/v1.17.0...v1.17.1"
    assert_includes changelog, "Hard-deleting a published recording"
    assert_includes upgrading, "## 1.17.0"
    assert_includes changelog, "## [1.17.0]"
    assert_includes changelog, "Bump to `1.17.0`."
    assert_includes changelog, "compare/v1.16.2...v1.17.0"
    assert_includes changelog, "edge_cache_signed_in_shell"
    assert_includes changelog, "/publishable_viewer/:uuid"
    assert_includes upgrading, "## 1.16.2"
    assert_includes changelog, "## [1.16.2]"
    assert_includes changelog, "Bump to `1.16.2`."
    assert_includes changelog, "compare/v1.16.1...v1.16.2"
    assert_includes changelog, "trashed_at DESC"
    assert_includes upgrading, "## 1.16.1"
    assert_includes changelog, "## [1.16.1]"
    assert_includes changelog, "Bump to `1.16.1`."
    assert_includes changelog, "compare/v1.16.0...v1.16.1"
    assert_includes changelog, "previous_state.slug"
    assert_includes upgrading, "## 1.16.0"
    assert_includes changelog, "## [1.16.0]"
    assert_includes changelog, "Bump to `1.16.0`."
    assert_includes changelog, "compare/v1.15.1...v1.16.0"
    assert_includes changelog, "purge_edge_cache!"
    assert_includes upgrading, "## 1.15.1"
    assert_includes changelog, "## [1.15.1]"
    assert_includes changelog, "Bump to `1.15.1`."
    assert_includes changelog, "compare/v1.15.0...v1.15.1"
    assert_includes changelog, "FlatPack empty state"
    assert_includes upgrading, "## 1.15.0"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.15.0]"
    assert_includes changelog, "Bump to `1.15.0`."
    assert_includes changelog, "compare/v1.14.0...v1.15.0"
    assert_includes changelog, "layout_slots: true"
    assert_includes upgrading, "## 1.14.0"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.14.0]"
    assert_includes changelog, "Bump to `1.14.0`."
    assert_includes changelog, "compare/v1.13.0...v1.14.0"
    assert_includes changelog, "seo_head_tags"
    assert_includes upgrading, "## 1.13.0"
    assert_includes changelog, "## [1.13.0]"
    assert_includes changelog, "Bump to `1.13.0`."
    assert_includes changelog, "compare/v1.12.1...v1.13.0"
    assert_includes changelog, "reload: true"
    assert_includes upgrading, "## 1.12.1"
    assert_includes changelog, "## [1.12.1]"
    assert_includes changelog, "phone menu"
    assert_includes upgrading, "## 1.12.0"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.12.0]"
    assert_includes changelog, "Bump to `1.12.0`."
    assert_includes changelog, "compare/v1.11.1...v1.12.0"
    assert_includes changelog, "publishable_saved_html"
    assert_includes upgrading, "## 1.11.1"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.11.1]"
    assert_includes changelog, "Bump to `1.11.1`."
    assert_includes changelog, "compare/v1.11.0...v1.11.1"
    assert_includes changelog, "406 Not Acceptable"
    assert_includes upgrading, "## 1.11.0"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.11.0]"
    assert_includes changelog, "Bump to `1.11.0`."
    assert_includes changelog, "compare/v1.10.0...v1.11.0"
    assert_includes changelog, "defaults:"
    assert_includes upgrading, "## 1.10.0"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.10.0]"
    assert_includes changelog, "Bump to `1.10.0`."
    assert_includes changelog, "compare/v1.9.0...v1.10.0"
    assert_includes changelog, "just_published"
    assert_includes upgrading, "## 1.9.0"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.9.0]"
    assert_includes changelog, "Bump to `1.9.0`."
    assert_includes changelog, "compare/v1.8.1...v1.9.0"
    assert_includes changelog, "publishable.publish"
    assert_includes upgrading, "## 1.8.1"
    assert_includes upgrading, "No migration."
    assert_includes changelog, "## [1.8.1]"
    assert_includes changelog, "Bump to `1.8.1`."
    assert_includes changelog, "compare/v1.8.0...v1.8.1"
    assert_includes changelog, "Couldn't publish. Please try again."
    assert_includes changelog, "## [1.8.0]"
    assert_includes changelog, "Bump to `1.8.0`."
    assert_includes changelog, "compare/v1.7.5...v1.8.0"
    assert_includes changelog, "screens_in_modal"
    assert_includes changelog, "0.2.27"
    assert_includes changelog, "importmap pin"
    assert_includes changelog, "## [1.7.5]"
    assert_includes changelog, "Bump to `1.7.5`."
    assert_includes changelog, "compare/v1.7.4...v1.7.5"
    assert_includes changelog, "no publishable child"
    assert_includes changelog, "## [1.7.4]"
    assert_includes changelog, "Bump to `1.7.4`."
    assert_includes changelog, "compare/v1.7.3...v1.7.4"
    assert_includes changelog, "Rails.cache"
    assert_includes changelog, "## [1.7.3]"
    assert_includes changelog, "Bump to `1.7.3`."
    assert_includes changelog, "compare/v1.7.2...v1.7.3"
    assert_includes changelog, "type: object"
    assert_includes changelog, "## [1.7.2]"
    assert_includes changelog, "Bump to `1.7.2`."
    assert_includes changelog, "compare/v1.7.1...v1.7.2"
    assert_includes changelog, "tag_suffix"
    assert_includes changelog, "## [1.7.1]"
    assert_includes changelog, "Bump to `1.7.1`."
    assert_includes changelog, "compare/v1.7.0...v1.7.1"
    assert_includes changelog, "## [1.7.0]"
    assert_includes changelog, "first_published_at"
    assert_includes changelog, "Bump to `1.7.0`."
    assert_includes changelog, "compare/v1.6.2...v1.7.0"
    assert_includes changelog, "## [1.6.2]"
    assert_includes changelog, "My Slug"
    assert_includes changelog, "compare/v1.6.1...v1.6.2"
    assert_includes changelog, "## [1.6.1]"
    assert_includes changelog, "Bump to `1.6.1`. No migration."
    assert_includes changelog, "compare/v1.6.0...v1.6.1"
    assert_includes changelog, "## [1.6.0]"
    assert_includes changelog, "config.warnings_for"
    assert_includes changelog, "compare/v1.5.0...v1.6.0"
    assert_includes changelog, "## [1.5.0]"
    assert_includes changelog, "Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations if they have not."
    assert_includes changelog, "flat_pack 0.2.0 is supported"
    assert_includes changelog, "compare/v1.4.0...v1.5.0"
    assert_includes changelog, "## [1.4.0]"
    assert_includes changelog, "No migration."
    assert_includes changelog, "publishable_description"
    assert_includes changelog, "## [1.3.2]"
    assert_includes changelog, "Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations."
    assert_includes changelog, "compare/v1.3.1...v1.3.2"
  end

  def test_readme_describes_publishable_addon
    readme_path = File.expand_path("../README.md", __dir__)
    readme_source = File.read(readme_path)

    assert_includes readme_source, "recording_studio_publishable"
    assert_includes readme_source, "RecordingStudio::Capabilities::Publishable.to"
    assert_includes readme_source, "published.recording_studio_publishable"
    assert_includes readme_source, "RecordingStudioPublishable.subscribe"
    assert_includes readme_source, "publishable_public_read"
    assert_includes readme_source, "config.warnings_for"
    assert_includes readme_source, "RecordingStudioPublishable.warnings_for"
    assert_includes readme_source, "Rails.application.routes.default_url_options"
    assert_includes readme_source, "publishable.publish"
    assert_includes readme_source, "RecordingStudio.register_gate"
    refute_includes readme_source, "# GemTemplate"
    refute_includes readme_source, "recording_studio_publishable("
    refute_includes readme_source, "ParentRecordable"
  end

  def test_dummy_home_page_uses_default_layout_table
    view_path = File.expand_path("dummy/app/views/home/index.html.erb", __dir__)
    view_source = File.read(view_path)
    layout_before = File.read(
      File.expand_path("dummy/app/views/recording_studio/_default_layout_before.html.erb", __dir__)
    )
    devise_layout = File.read(
      File.expand_path("dummy/app/views/layouts/application.html.erb", __dir__)
    )

    assert_includes File.read(
      File.expand_path("dummy/app/views/layouts/flat_pack/_top_nav.html.erb", __dir__)
    ), "dummy_language_selector"
    assert_includes view_source, "dummy_page_nav"
    assert_includes view_source, "FlatPack::Table::Component"
    assert_includes view_source, 'register_page_nav "Page"'
    assert_includes view_source, 'icon: "plus"'
    refute_includes view_source, "Add page"
    refute_includes view_source, "Dummy publishables"
    refute File.exist?(
      File.expand_path("dummy/app/views/layouts/recording_studio/default_layout.html.erb", __dir__)
    )
    assert_includes layout_before, "dummy_language_selector"
    assert_includes layout_before, "dummy_host_chrome"
    assert_includes devise_layout, "dummy_document_attributes"
  end

  def test_publish_search_screen_uses_plain_field_labels
    view_source = File.read(
      File.expand_path("../app/views/recording_studio_publishable/publishables/search.html.erb", __dir__)
    )

    refute_includes view_source, "FlatPack::Accordion::Component"
    refute_includes view_source, "title: \"Search engines\""
    refute_includes view_source, "Title in search"
    refute_includes view_source, "Description in search"
    refute_includes view_source, "Search listing"
    refute_includes view_source, "Hide from search"
    refute_includes view_source, "Original URL"
    refute_includes view_source, "Keep this out of search engines"
    assert_includes view_source, "FlatPack::Collapse::Component"
    assert_includes view_source, "FlatPack::Checkbox::Component"
    assert_includes view_source, 'publishable_t("form.advanced")'
    assert_includes view_source, 'publishable_t("form.canonical_url")'
    assert_includes view_source, 'publishable_t("form.canonical_help")'
    assert_includes view_source, 'publishable_t("form.noindex")'
    assert_includes view_source, 'publishable_t("form.noindex_help")'
    assert_includes view_source, 'publishable_t("form.title")'
    assert_includes view_source, 'publishable_t("form.description")'
    assert_includes view_source, 'publishable_t("form.description_help")'
    title_index = view_source.index('publishable_t("form.title")')
    slug_index = view_source.index('publishable_t("form.slug")')
    description_index = view_source.index('publishable_t("form.description")')
    noindex_index = view_source.index('publishable_t("form.noindex")')
    canonical_index = view_source.index('publishable_t("form.canonical_url")')
    assert title_index < slug_index
    assert slug_index < description_index
    assert description_index < noindex_index
    assert noindex_index < canonical_index
  end

  def test_publish_jobs_omits_schedule_when_scheduling_is_off
    listed = RecordingStudioPublishable::PublishJobs.listed(schedule_enabled: false)

    refute_includes listed.map(&:key), :schedule
    assert_equal %i[search social], listed.map(&:key)
  end

  def test_summary_card_and_published_fallback_use_i18n_keys
    summary = File.read(
      File.expand_path("../app/views/recording_studio_publishable/components/_summary_card.html.erb", __dir__)
    )
    published = File.read(
      File.expand_path("../app/views/recording_studio_publishable/published/show.html.erb", __dir__)
    )
    layout = File.read(
      File.expand_path("../app/views/layouts/recording_studio_publishable/application.html.erb", __dir__)
    )

    assert_includes summary, 'publishable_t("summary.title")'
    assert_includes summary, 'publishable_t("summary.subtitle")'
    assert_includes summary, 'publishable_t("summary.empty")'
    assert_includes summary, 'publishable_t("summary.slug", default: "Slug") %>:'
    assert_includes summary, 'publishable_t("summary.canonical_path", default: "Canonical path") %>:'
    assert_includes summary, 'publishable_t("summary.publish_window", default: "Publish window") %>:'
    assert_includes summary, 'publishable_t("summary.seo_title", default: "SEO title") %>:'
    refute_includes summary, 'title: "Summary"'
    assert_includes published, 'publishable_t("published.fallback_subtitle")'
    assert_includes published, 'publishable_t("published.parent_recordable", default: "Parent recordable") %>:'
    assert_includes published, 'publishable_t("published.current_title", default: "Current title") %>:'
    assert_includes published, 'publishable_t("published.canonical_url", default: "Canonical URL") %>:'
    assert_includes published, 'publishable_t("published.social_card", default: "Social card") %>:'
    refute_includes published, "Published from the parent recording's current recordable."
    assert_includes layout, 'publishable_t("layout.title", default: "Recording Studio Publishable")'
  end
end
