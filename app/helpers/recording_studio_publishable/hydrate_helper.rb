# frozen_string_literal: true

module RecordingStudioPublishable
  module HydrateHelper
    def publishable_anonymous_shell?
      if controller.respond_to?(:request) &&
         RecordingStudioPublishable::AnonymousShell.active?(controller.request)
        return true
      end
      return controller.publishable_anonymous_shell? if controller.respond_to?(:publishable_anonymous_shell?)

      false
    end

    def publishable_edge_cache_shell?
      publishable_anonymous_shell?
    end

    def publishable_hydrate_root
      return unless RecordingStudioPublishable.configuration.edge_cache_signed_in_shell?
      return unless publishable_anonymous_shell?

      uuid = publishable_hydrate_uuid
      return if uuid.blank?

      tag.div(hidden: true, data: publishable_hydrate_data(uuid))
    end

    def publishable_hydrate_slot(slot_name, **html_options, &)
      name = slot_name.to_s
      data = (html_options[:data] || {}).merge(publishable_hydrate_slot: name)
      tag.div(**html_options.merge(data: data), &)
    end

    private

    def publishable_hydrate_data(uuid)
      {
        controller: "publishable-hydrate",
        publishable_hydrate_url_value: publishable_viewer_href(uuid),
        publishable_hydrate_hint_cookie_value: RecordingStudioPublishable.configuration.viewer_hint_cookie_name
      }
    end

    def publishable_hydrate_uuid
      recording = instance_variable_get(:@publishable_recording) if instance_variable_defined?(:@publishable_recording)
      recording ||= controller.instance_variable_get(:@publishable_recording) if controller
      recording&.id
    end

    def publishable_viewer_href(uuid)
      if respond_to?(:recording_studio_publishable) &&
         recording_studio_publishable.respond_to?(:publishable_viewer_path)
        return recording_studio_publishable.publishable_viewer_path(uuid)
      end

      RecordingStudioPublishable::Engine.routes.url_helpers.publishable_viewer_path(uuid)
    end
  end
end
