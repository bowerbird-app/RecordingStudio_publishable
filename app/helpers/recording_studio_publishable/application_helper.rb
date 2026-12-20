# frozen_string_literal: true

module RecordingStudioPublishable
  module ApplicationHelper # rubocop:disable Metrics/ModuleLength
    include CopyHelper
    include ShareHelper

    DEFAULT_SOCIAL_IMAGE_WIDTH = 1200
    DEFAULT_SOCIAL_IMAGE_HEIGHT = 630
    DEFAULT_SOCIAL_IMAGE_VARIANT = :social_share

    def publishable_head_tags(publishable_recording: nil, publishable: nil, parent_recordable: nil,
                              public_url: nil, description: nil, canonical_url: nil,
                              social_title: nil, social_description: nil, social_image_url: nil,
                              social_image_width: nil, social_image_height: nil)
      publishable_recording ||= instance_variable_defined?(:@publishable_recording) ? @publishable_recording : nil
      publishable ||= instance_variable_defined?(:@publishable) ? @publishable : nil
      parent_recordable ||= instance_variable_defined?(:@parent_recordable) ? @parent_recordable : nil
      parent_recordable ||= publishable_recording&.parent_recording&.recordable

      return "".html_safe if publishable.blank? || publishable_recording.blank?

      return tag.meta(name: "robots", content: "noindex,nofollow") if publishable_preview?

      return "".html_safe unless publishable.currently_published?

      public_url ||= publishable_public_url(
        publishable_recording: publishable_recording,
        publishable: publishable,
        parent_recordable_type: publishable_recording.parent_recording&.recordable_type
      )

      metadata = head_metadata(publishable_recording, publishable, parent_recordable)
      seo_enabled = seo_enabled_for_publishable?(publishable_recording: publishable_recording)
      robots = robots_content_for(publishable)
      description = metadata.meta_description(explicit: description) if seo_enabled
      if seo_enabled && canonical_url.blank?
        canonical_url = canonical_url_for(publishable: publishable, public_url: public_url)
      end
      social_title = metadata.social_title(explicit: social_title)
      social_description = metadata.social_description(explicit: social_description)
      image_url, image_width, image_height = head_image(
        metadata,
        explicit: social_image_url,
        publishable: publishable,
        width: social_image_width,
        height: social_image_height
      )
      site_name = metadata.site_name

      tag_rows = []
      if seo_enabled
        tag_rows << tag.meta(name: "description", content: description) if description.present?
        tag_rows << tag.link(rel: "canonical", href: canonical_url) if canonical_url.present?
      end
      tag_rows << tag.meta(name: "robots", content: robots) if robots.present?
      tag_rows << tag.meta(property: "og:type", content: "article")
      tag_rows << tag.meta(property: "og:site_name", content: site_name) if site_name.present?
      tag_rows << tag.meta(property: "og:title", content: social_title)
      tag_rows << tag.meta(property: "og:description", content: social_description) if social_description.present?
      tag_rows << tag.meta(property: "og:url", content: public_url) if public_url.present?
      tag_rows << tag.meta(property: "og:image", content: image_url) if image_url.present?
      tag_rows << tag.meta(property: "og:image:width", content: image_width) if image_width.present?
      tag_rows << tag.meta(property: "og:image:height", content: image_height) if image_height.present?
      tag_rows << tag.meta(name: "twitter:card", content: image_url.present? ? "summary_large_image" : "summary")
      tag_rows << tag.meta(name: "twitter:title", content: social_title)
      tag_rows << tag.meta(name: "twitter:description", content: social_description) if social_description.present?
      tag_rows << tag.meta(name: "twitter:image", content: image_url) if image_url.present?

      safe_join(tag_rows, "\n")
    end

    def publishable_document_title(publishable_recording: nil, publishable: nil, parent_recordable: nil, title: nil)
      publishable_recording ||= instance_variable_defined?(:@publishable_recording) ? @publishable_recording : nil
      publishable ||= instance_variable_defined?(:@publishable) ? @publishable : nil
      parent_recordable ||= instance_variable_defined?(:@parent_recordable) ? @parent_recordable : nil
      parent_recordable ||= publishable_recording&.parent_recording&.recordable

      return if publishable.blank? || publishable_recording.blank?
      return unless publishable.currently_published? || publishable_preview?
      return title.presence if title.present?

      head_metadata(publishable_recording, publishable, parent_recordable).document_title
    end

    def render_publishable_status_badge(publishable)
      render RecordingStudioPublishable::StatusBadge::Component.new(publishable: publishable)
    end

    def publishable_quick_actions_for(recording, **)
      RecordingStudioPublishable::QuickActions::Component.new(recording: recording, **)
    end

    def publishable_quick_actions_list_for(recording, **)
      RecordingStudioPublishable::QuickActions::ListComponent.new(recording: recording, **)
    end

    def render_publishable_quick_actions(recording, **)
      render publishable_quick_actions_for(recording, **)
    end

    def render_publishable_quick_actions_list(recording, **)
      render publishable_quick_actions_list_for(recording, **)
    end

    def publishable_after_publish_after_reload(recording)
      return unless flash[:publishable_just_published].present?
      return if @publishable_after_publish_after_reload

      @publishable_after_publish_after_reload = true
      recording.reload if recording.respond_to?(:reload)
      publishable = recording.respond_to?(:current_publishable) ? recording.current_publishable : nil
      return unless RecordingStudioPublishable::AfterPublish.live_publishable?(publishable)

      signal = RecordingStudioPublishable::AfterPublish.for(recording.recordable_type).signal_for(
        recording: recording,
        base_url: request.base_url
      )
      return unless signal.toast? || signal.modal?

      render RecordingStudioPublishable::AfterPublish::Component.new(signal: signal, toast: true)
    end

    def publishable_open_graph?
      return false if publishable_preview?

      publishable = assigned_publishable(:@publishable)
      recording = assigned_publishable(:@publishable_recording)
      return false if publishable.blank? || recording.blank?

      RecordingStudioPublishable::Metadata.live?(publishable)
    end

    def publishable_preview?
      return true if instance_variable_defined?(:@publishable_preview) && @publishable_preview
      return false unless defined?(controller) && controller.respond_to?(:action_name)

      controller.is_a?(RecordingStudioPublishable::PublishablesController) && controller.action_name == "preview"
    end

    def publishable_hides_host_chrome?
      return true if defined?(controller) && controller.is_a?(RecordingStudioPublishable::PublishedController)

      publishable_preview?
    end

    def publishable_management_nav(title:, subtitle: nil, back_href: nil, back_tooltip: nil,
                                   anchor_href: nil, anchor_tooltip: nil)
      content_for(:title, title)
      content_for(:subtitle, subtitle) if subtitle.present?
      return unless respond_to?(:flat_pack_page_nav)

      flat_pack_page_nav(
        round: true,
        style: :default,
        back_href: back_href,
        back_tooltip: back_tooltip,
        anchor_href: anchor_href,
        anchor_tooltip: anchor_tooltip
      )
    end

    def publishable_hides_page_nav_right?
      return true if publishable_hides_host_chrome?
      return false unless defined?(controller)

      controller.is_a?(RecordingStudioPublishable::PublishablesController)
    end

    def publishable_preview_badge
      return unless publishable_preview?

      render FlatPack::Badge::Component.new(text: Copy.t("preview.badge"), style: :warning, size: :sm)
    end

    private

    def publishable_public_url(publishable_recording:, publishable:, parent_recordable_type: nil)
      parent_recordable = publishable_recording&.parent_recording&.recordable
      path = parent_recordable.respond_to?(:published_url) ? parent_recordable.published_url : nil
      path ||= RecordingStudioPublishable::Routing.url_for(
        publishable_recording: publishable_recording,
        publishable: publishable,
        parent_recordable_type: parent_recordable_type || publishable_recording&.parent_recording&.recordable_type
      )

      absolute_url_for(path)
    rescue StandardError
      path
    end

    def resolved_social_image_url(publishable:)
      return unless publishable.respond_to?(:social_image_attached?) && publishable.social_image_attached?

      attachment_recording = publishable.try(:social_image_attachment_recording)
      return if attachment_recording.blank?
      return unless respond_to?(:recording_studio_attachable)

      attachable_routes = recording_studio_attachable
      return unless attachable_routes.respond_to?(:attachment_preview_file_path)

      path = attachable_routes.attachment_preview_file_path(
        attachment_recording,
        variant_name: DEFAULT_SOCIAL_IMAGE_VARIANT
      )

      absolute_url_for(path)
    rescue StandardError
      nil
    end

    def absolute_url_for(path)
      return path if path.blank?
      return path if path.to_s.match?(%r{\Ahttps?://}i)

      return path unless respond_to?(:request) && request.respond_to?(:base_url) && request.base_url.present?

      "#{request.base_url}#{path}"
    end

    def seo_enabled_for_publishable?(publishable_recording:)
      recordable_type = publishable_recording&.parent_recording&.recordable_type
      return true if recordable_type.blank?

      RecordingStudioPublishable.configuration.seo_enabled_for(recordable_type)
    rescue StandardError
      true
    end

    def head_metadata(publishable_recording, publishable, parent_recordable)
      parent = publishable_recording.respond_to?(:parent_recording) ? publishable_recording.parent_recording : nil
      RecordingStudioPublishable::Metadata.for(
        recording: parent,
        publishable: publishable,
        recordable: parent_recordable
      )
    end

    def head_image(metadata, explicit:, publishable:, width:, height:)
      attached = explicit.blank? && social_image_attached?(publishable)
      attachment_url = attached ? resolved_social_image_url(publishable: publishable) : nil
      url = absolute_url_for(metadata.image_url(explicit: explicit, attachment_url: attachment_url, attached: attached))
      return [url, nil, nil] if url.blank? || default_image?(explicit, attached, attachment_url)

      [url, width.presence || DEFAULT_SOCIAL_IMAGE_WIDTH, height.presence || DEFAULT_SOCIAL_IMAGE_HEIGHT]
    end

    def default_image?(explicit, attached, attachment_url)
      explicit.blank? && !attached && attachment_url.blank?
    end

    def social_image_attached?(publishable)
      publishable.respond_to?(:social_image_attached?) && publishable.social_image_attached?
    rescue StandardError
      false
    end

    def assigned_publishable(name)
      return unless instance_variable_defined?(name)

      instance_variable_get(name)
    end

    def canonical_url_for(publishable:, public_url:)
      publishable.try(:canonical_url).presence || public_url.presence
    end

    def robots_content_for(publishable)
      return publishable.robots_value if publishable.respond_to?(:robots_value)

      publishable.try(:meta_robots).to_s.strip.presence ||
        RecordingStudioPublishable::Publishable::DEFAULT_ROBOTS
    end
  end
end
