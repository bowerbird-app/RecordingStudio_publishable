# frozen_string_literal: true

require_relative "seo_helper"
require_relative "head_tags_helper"
require_relative "hydrate_helper"

module RecordingStudioPublishable
  module ApplicationHelper
    include CopyHelper
    include ShareHelper
    include SeoHelper
    include HeadTagsHelper
    include HydrateHelper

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

    def assigned_publishable(name)
      return unless instance_variable_defined?(name)

      instance_variable_get(name)
    end
  end
end
