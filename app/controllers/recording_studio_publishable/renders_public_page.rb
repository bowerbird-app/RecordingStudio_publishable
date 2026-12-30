# frozen_string_literal: true

module RecordingStudioPublishable
  module RendersPublicPage
    extend ActiveSupport::Concern

    private

    def render_public_publishable_page(publishable_recording, preview: false)
      assign_public_publishable(publishable_recording)
      return private_not_found unless public_page_allowed?(preview)
      return if redirect_stale_public_slug?(preview)

      @publishable_preview = preview
      assign_parent_recordable_context(publishable_recording)
      # Published check above. Resolve the viewer, then the hook, then freshness.
      RecordingStudioPublishable::HttpCache.prepare_viewer!(self)
      return if RecordingStudioPublishable::HttpCache.apply(self, preview: preview) == :not_modified

      render_decided_public_publishable_page
    end

    # A public cacheable page is one shared copy. Render it in the default
    # locale so the first visitor's language cannot land in that copy.
    # Nothing on the page is translated before HttpCache.apply: assignment,
    # the live check, the slug redirect, viewer setup, and the cache hook
    # do not render HTML.
    def render_decided_public_publishable_page
      if public_cacheable_http_response?
        I18n.with_locale(I18n.default_locale) { finish_public_publishable_page }
      else
        finish_public_publishable_page
      end
    end

    def finish_public_publishable_page
      return if serve_saved_public_html

      prepare_public_controller_context(public_renderer)
      render_public_template(public_template, public_layout)
      RecordingStudioPublishable::SavedHtml.store_from(self)
      RecordingStudioPublishable::HttpCache.reapply(self)
    end

    def public_cacheable_http_response?
      return false unless request.respond_to?(:env)

      decision = request.env[RecordingStudioPublishable::HttpCache::ENV_KEY]
      decision.is_a?(Hash) && decision[:public] == true
    end

    def serve_saved_public_html
      return unless RecordingStudioPublishable::SavedHtml.serve(self)

      RecordingStudioPublishable::HttpCache.reapply(self)
      true
    end

    def private_not_found
      unless html_public_format?
        head :not_found
        RecordingStudioPublishable::HttpCache.deny!(self)
        return
      end

      prepare_public_not_found
      render_public_not_found
      RecordingStudioPublishable::HttpCache.deny!(self)
    end

    def prepare_public_not_found
      assign_not_found_layout_parent
      clear_public_not_found_assigns
    end

    def assign_not_found_layout_parent
      return if @parent_recording.present?
      return unless @publishable_recording

      @parent_recording = @publishable_recording.parent_recording
    end

    # Keep unpublished titles, slugs, and ids out of the 404 layout and helpers.
    def clear_public_not_found_assigns
      @publishable = nil
      @publishable_recording = nil
      @parent_recordable = nil
      @recording = nil
      @recordable = nil
    end

    def render_public_not_found
      prepend_view_path(Rails.root.join("app/views")) if defined?(Rails)
      render template: "recording_studio_publishable/published/not_found",
             layout: public_layout,
             status: :not_found,
             formats: [:html]
    end

    def assign_public_publishable(publishable_recording)
      @publishable_recording = publishable_recording
      @publishable = publishable_recording&.recordable
    end

    def public_page_allowed?(preview)
      @publishable.present? && (preview || @publishable.currently_published?)
    end

    def redirect_stale_public_slug?(preview)
      return false if preview

      canonical_path = public_canonical_path_for(@publishable_recording)
      return false unless stale_slug? && canonical_path.present?

      redirect_to_canonical_path(canonical_path)
      true
    end

    def public_canonical_path_for(publishable_recording)
      parent_recordable = publishable_recording.parent_recording&.recordable
      return unless parent_recordable.respond_to?(:published_url)

      parent_recordable.published_url
    end

    def stale_slug?
      return false unless params.key?(:slug)

      params[:slug].to_s != @publishable.slug.to_s
    end

    def redirect_to_canonical_path(canonical_path)
      redirect_to canonical_path,
                  status: RecordingStudioPublishable.configuration.canonical_redirect_status,
                  allow_other_host: false
    end

    def assign_parent_recordable_context(publishable_recording)
      @parent_recording = publishable_recording.parent_recording
      @parent_recordable = @parent_recording&.recordable
      @recording = @parent_recording
      @recordable = @parent_recordable
      assign_parent_recordable_instance_variable
    end

    def public_renderer
      RecordingStudioPublishable.configuration.public_renderer_for(@parent_recording&.recordable_type)
    end

    def public_template
      public_renderer.template_path
    end

    def public_layout
      resolve_public_layout
    end

    # Per-type public_layout wins, including false (no layout). Nil uses the
    # gem layout, then RecordingStudio.configuration.layout, then the default.
    def resolve_public_layout
      explicit = public_renderer.layout
      return explicit unless explicit.nil?

      resolved = RecordingStudio::Layout.resolve(
        RecordingStudioPublishable.configuration.layout,
        controller: self
      )
      return resolved unless resolved.nil?

      RecordingStudio.configuration.resolved_layout(controller: self)
    end

    def prepare_public_controller_context(renderer)
      controller_class = resolve_public_controller_class(renderer.controller)
      return unless controller_class

      action_name = renderer.action.presence || :show
      return unless controller_class.action_methods.include?(action_name.to_s)

      public_controller = controller_class.new
      seed_public_controller_assigns(public_controller)
      seed_public_controller_request(public_controller)
      run_public_inner_controller(public_controller, action_name)
      merge_public_controller_assigns(public_controller)
    rescue StandardError
      nil
    ensure
      RecordingStudioPublishable::AnonymousShell.reassert_anonymous_actor!(request) if request
    end

    def resolve_public_controller_class(controller_name)
      return if controller_name.blank?

      controller_class_name = controller_name.to_s
      unless controller_class_name.end_with?("Controller")
        controller_class_name = "#{controller_class_name.camelize}Controller"
      end
      controller_class = controller_class_name.safe_constantize
      return if controller_class.blank?
      return unless controller_class < ActionController::Base

      controller_class
    rescue NameError
      nil
    end

    def run_public_inner_controller(public_controller, action_name)
      RecordingStudioPublishable::AnonymousShell.apply_to_inner!(public_controller)
      public_controller.public_send(action_name)
      RecordingStudioPublishable::AnonymousShell.reassert_anonymous_actor!(request)
    end

    def seed_public_controller_assigns(public_controller)
      view_assigns.each do |name, value|
        public_controller.instance_variable_set("@#{name}", value)
      end
    end

    def seed_public_controller_request(public_controller)
      return unless public_controller.respond_to?(:set_request!) && public_controller.respond_to?(:set_response!)

      public_controller.set_request!(request) if request
      public_controller.set_response!(ActionDispatch::Response.new)
    rescue StandardError
      nil
    end

    def merge_public_controller_assigns(public_controller)
      public_controller.view_assigns.each do |name, value|
        instance_variable_set("@#{name}", value)
      end
    end

    def render_public_template(template, layout)
      prepend_view_path(Rails.root.join("app/views")) if defined?(Rails)
      render template: template, layout: layout
    rescue ActionView::MissingTemplate
      unless html_public_format?
        head :not_acceptable
        RecordingStudioPublishable::HttpCache.deny!(self)
        return
      end

      render template: "recording_studio_publishable/published/show", layout: layout
    end

    # Turbo Stream's MIME type includes "html", so format.html? is true for it.
    def html_public_format?
      format = request.format
      format.nil? || format.symbol == :html
    end

    def assign_parent_recordable_instance_variable
      return unless @parent_recordable && @parent_recording&.recordable_type.present?

      variable_name = @parent_recording.recordable_type.to_s.demodulize.underscore
      instance_variable_set("@#{variable_name}", @parent_recordable)
    end
  end
end
