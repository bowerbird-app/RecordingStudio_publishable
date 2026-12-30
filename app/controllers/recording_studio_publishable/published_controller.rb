# frozen_string_literal: true

module RecordingStudioPublishable
  class PublishedController < ApplicationController
    include RendersPublicPage

    skip_before_action :authenticate_user!, raise: false
    prepend_before_action :prepare_anonymous_shell
    helper_method :publishable_anonymous_shell?, :publishable_edge_cache_shell?

    def show
      render_public_publishable_page(find_publishable_recording)
    end

    def current_user
      return if publishable_anonymous_shell?

      super if defined?(super)
    end

    def user_signed_in?
      return false if publishable_anonymous_shell?

      defined?(super) ? super : false
    end

    def flash
      return anonymous_shell_flash if publishable_anonymous_shell?

      super
    end

    def publishable_anonymous_shell?
      RecordingStudioPublishable::AnonymousShell.marked?(self)
    end

    def publishable_edge_cache_shell?
      publishable_anonymous_shell?
    end

    # Edge-cached anonymous HTML must be one default-locale document for every
    # visitor. Internationalization treats this as the explicit locale signal.
    def recording_studio_explicit_locale
      return I18n.default_locale if publishable_anonymous_shell?

      super if defined?(super)
    end

    private

    def prepare_anonymous_shell
      RecordingStudioPublishable::AnonymousShell.mark!(self)
      return unless publishable_anonymous_shell?

      RecordingStudioPublishable::HttpCache.skip_session!(request)
      RecordingStudioPublishable::AnonymousShell.clear_current_actor
    end

    def anonymous_shell_flash
      @anonymous_shell_flash ||= ActionDispatch::Flash::FlashHash.new
    end

    def find_publishable_recording
      uuid = params[:uuid].presence
      return unless uuid

      RecordingStudio::Recording.kept.find_by(
        id: uuid,
        recordable_type: RecordingStudioPublishable::Publishable.name
      )
    end
  end
end
