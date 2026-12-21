# frozen_string_literal: true

require_relative "seo_helper"

module RecordingStudioPublishable
  module HeadTagsHelper
    include SeoHelper

    DEFAULT_SOCIAL_IMAGE_WIDTH = 1200
    DEFAULT_SOCIAL_IMAGE_HEIGHT = 630
    DEFAULT_SOCIAL_IMAGE_VARIANT = :social_share

    def publishable_head_tags(publishable_recording: nil, publishable: nil, parent_recordable: nil,
                              public_url: nil, description: nil, canonical_url: nil,
                              social_title: nil, social_description: nil, social_image_url: nil,
                              social_image_width: nil, social_image_height: nil,
                              layout_slots: false)
      publishable_recording, publishable, parent_recordable = publishable_head_subjects(
        publishable_recording, publishable, parent_recordable
      )
      return "".html_safe if publishable.blank? || publishable_recording.blank?

      if publishable_preview?
        fill_preview_document_title(publishable_recording, publishable, parent_recordable) if layout_slots
        return tag.meta(name: "robots", content: "noindex,nofollow")
      end

      return "".html_safe unless publishable.currently_published?

      fields = publishable_head_fields(
        publishable_recording, publishable, parent_recordable,
        public_url: public_url,
        description: description,
        canonical_url: canonical_url,
        social_title: social_title,
        social_description: social_description,
        social_image_url: social_image_url,
        social_image_width: social_image_width,
        social_image_height: social_image_height,
        layout_slots: layout_slots
      )
      fill_seo_layout_slots(fields) if layout_slots
      RecordingStudioPublishable::HeadTags.render(self, fields, layout_slots: layout_slots)
    end

    def publishable_document_title(publishable_recording: nil, publishable: nil, parent_recordable: nil, title: nil)
      publishable_recording, publishable, parent_recordable = publishable_head_subjects(
        publishable_recording, publishable, parent_recordable
      )
      return if publishable.blank? || publishable_recording.blank?
      return unless publishable.currently_published? || publishable_preview?
      return title.presence if title.present?

      head_metadata(publishable_recording, publishable, parent_recordable).document_title
    end

    def publishable_preview?
      return true if instance_variable_defined?(:@publishable_preview) && @publishable_preview
      return false unless defined?(controller) && controller.respond_to?(:action_name)

      controller.is_a?(RecordingStudioPublishable::PublishablesController) && controller.action_name == "preview"
    end

    private

    def publishable_head_subjects(publishable_recording, publishable, parent_recordable)
      publishable_recording ||= instance_variable_defined?(:@publishable_recording) ? @publishable_recording : nil
      publishable ||= instance_variable_defined?(:@publishable) ? @publishable : nil
      parent_recordable ||= instance_variable_defined?(:@parent_recordable) ? @parent_recordable : nil
      parent_recordable ||= publishable_recording&.parent_recording&.recordable
      [publishable_recording, publishable, parent_recordable]
    end

    def fill_preview_document_title(publishable_recording, publishable, parent_recordable)
      title = head_metadata(publishable_recording, publishable, parent_recordable).document_title
      fill_seo_layout_slots(title: title)
    end

    def publishable_head_fields(publishable_recording, publishable, parent_recordable, public_url:, description:,
                                canonical_url:, social_title:, social_description:, social_image_url:,
                                social_image_width:, social_image_height:, layout_slots:)
      public_url ||= publishable_public_url(
        publishable_recording: publishable_recording,
        publishable: publishable,
        parent_recordable_type: publishable_recording.parent_recording&.recordable_type
      )
      metadata = head_metadata(publishable_recording, publishable, parent_recordable)
      seo_enabled = seo_enabled_for_publishable?(publishable_recording: publishable_recording)
      description = metadata.meta_description(explicit: description) if seo_enabled
      if seo_enabled && canonical_url.blank?
        canonical_url = canonical_url_for(publishable: publishable, public_url: public_url)
      end
      image_url, image_width, image_height = head_image(
        metadata,
        explicit: social_image_url,
        publishable: publishable,
        width: social_image_width,
        height: social_image_height
      )

      fields = {
        description: seo_enabled ? description : nil,
        canonical_url: seo_enabled ? canonical_url : nil,
        robots: robots_content_for(publishable),
        og_type: "article",
        site_name: metadata.site_name,
        og_title: metadata.social_title(explicit: social_title),
        og_description: metadata.social_description(explicit: social_description),
        og_url: public_url,
        image_url: image_url,
        image_width: image_width,
        image_height: image_height
      }
      fields[:title] = metadata.document_title if layout_slots
      fields
    end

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
      RecordingStudioPublishable::HeadTags.absolute_url(self, path)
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
