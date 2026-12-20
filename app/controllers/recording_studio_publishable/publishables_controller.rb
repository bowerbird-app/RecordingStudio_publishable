# frozen_string_literal: true

require "recording_studio_publishable/publish_jobs"
require "recording_studio_publishable/page_link"

module RecordingStudioPublishable
  class PublishablesController < ApplicationController
    include RendersPublicPage

    skip_before_action :authenticate_user!, only: :preview, raise: false
    before_action :load_parent_recording
    before_action -> { authorize_publishable_management!(@parent_recording) }, except: :preview
    before_action :ensure_publishable_child, except: %i[preview update transition]

    def edit
      assign_publishable_hub_state
    end

    def schedule
      return redirect_to_edit unless schedule_enabled_for_recordable?

      assign_publishable_form_state
    end

    def search
      assign_publishable_form_state
    end

    def social
      assign_publishable_form_state
    end

    def preview
      return private_not_found unless preview_authorized?

      publishable_recording = recording_to_preview
      return private_not_found if publishable_recording.blank?

      render_public_publishable_page(publishable_recording, preview: true)
    end

    def success
      return redirect_to_edit unless flash[:publishable_success]

      @publishable_warnings = Array(flash[:publishable_warnings])
      assign_publishable_success_state
    end

    def update
      previous_publishable = publishable_snapshot
      job = current_publish_job

      if job.blank?
        return update_without_section if request.format.json?

        return redirect_to_edit
      end

      return redirect_to_edit if job.key == :schedule && !schedule_enabled_for_recordable?

      result = RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: @parent_recording,
        attributes: publishable_params,
        actor: current_publishable_actor
      )

      if result.success?
        return render_json_update(previous_publishable) if request.format.json?
        return render_modal_save(job, previous_publishable) if modal_save?(job)

        return redirect_to_job(job, notice: job.notice)
      end

      render_publish_denial(result, job: job)
      return if performed?

      return render json: { error: result.error }, status: :unprocessable_entity if request.format.json?
      return render_modal_failure(job, result) if modal_save?(job)

      Rails.logger.warn("[PublishablesController#update] failure: #{result.error.inspect}")
      redirect_to_job(job, alert: result.error.presence || Copy.t("flashes.save_failed"))
    end

    def transition
      previous_publishable = @parent_recording.publishable_child_recording&.recordable&.dup
      result = RecordingStudioPublishable::Services::Publishables::Transition.call(
        parent_recording: @parent_recording,
        transition: params[:transition],
        actor: current_publishable_actor
      )
      render_publish_denial(result)
      return if performed?

      if request.format.json?
        return render json: { error: result.error }, status: :unprocessable_entity if result.failure?

        publishable = @parent_recording.reload.publishable_child_recording&.recordable
        return render json: { error: Copy.t("flashes.not_found") }, status: :unprocessable_entity if publishable.blank?

        scheduled = publishable.scheduled_for_future?
        payload = {
          status: publishable.published_state? ? "published" : "draft",
          timing_copy: timing_copy_for(publishable),
          scheduled_for_future: scheduled,
          publish_at_input_value: datetime_input_value_for(publishable.publish_at, publishable),
          unpublish_at_input_value: datetime_input_value_for(publishable.unpublish_at, publishable),
          time_zone: publishable.time_zone,
          just_published: RecordingStudioPublishable::AfterPublish.went_live?(
            previous: previous_publishable,
            current: publishable
          )
        }
        warnings = transition_warnings
        payload[:warnings] = warnings if warnings.any?

        return render json: payload
      end

      publishable = @parent_recording.reload.publishable_child_recording&.recordable
      warnings = result.success? ? transition_warnings : []
      if inline_transition?
        return respond_inline_transition(result, publishable, warnings: warnings, previous: previous_publishable)
      end

      return redirect_to_edit(alert: Copy.t("flashes.not_found")) if publishable.blank?

      if publish_success_transition?(previous_publishable, publishable)
        return redirect_to_publish_success(
          warnings: warnings,
          just_published: RecordingStudioPublishable::AfterPublish.went_live?(
            previous: previous_publishable,
            current: publishable
          )
        )
      end

      redirect_to_edit(notice: transition_notice(result, warnings: warnings), alert: transition_alert(result))
    end

    private

    def load_parent_recording
      requested_recording = RecordingStudio::Recording.find(params[:recording_id])
      @parent_recording = canonical_parent_recording_for(requested_recording)
    end

    def canonical_parent_recording_for(recording)
      return recording unless recording.recordable_type == RecordingStudioPublishable::Publishable.name

      recording.parent_recording || recording
    end

    def ensure_publishable_child
      result = RecordingStudioPublishable::Services::Publishables::EnsureChild.call(
        parent_recording: @parent_recording,
        actor: current_publishable_actor
      )
      return unless result.failure?

      flash.now[:alert] = result.error
      render plain: result.error, status: :unprocessable_entity
    end

    def current_publish_job
      RecordingStudioPublishable::PublishJobs.fetch(params[:section])
    end

    def publishable_params
      permitted = params.require(:publishable).permit(*permitted_publishable_attributes)
      return permitted unless current_publish_job&.key == :schedule
      return permitted if permitted[:publish_at].blank?

      permitted.merge(status: "published")
    end

    def permitted_publishable_attributes
      job = current_publish_job
      return capability_publishable_attributes if job.blank?

      job.attributes & capability_publishable_attributes
    end

    def capability_publishable_attributes
      attributes = %i[
        status social_title social_description social_image_attachment_recording_id slug
      ]

      attributes.concat(%i[publish_at unpublish_at time_zone]) if schedule_enabled_for_recordable?

      attributes.concat(%i[canonical_url meta_robots])
      attributes.concat(%i[seo_title seo_description]) if seo_enabled_for_recordable?

      attributes
    end

    def assign_publishable_hub_state
      @management_close_url = management_close_url
      @recordable_name = parent_page_name
      @page_link = RecordingStudioPublishable::PageLink.for(
        recording: @parent_recording,
        preview_href: preview_recording_publishable_path(recording_id: @parent_recording.id)
      )
      @publish_jobs = RecordingStudioPublishable::PublishJobs.listed(schedule_enabled: schedule_enabled_for_recordable?)
    end

    def assign_publishable_form_state
      @job = RecordingStudioPublishable::PublishJobs.fetch(action_name)
      @publishable_recording = @parent_recording.publishable_child_recording
      @publishable = @publishable_recording&.recordable || RecordingStudioPublishable::Publishable.new(status: :draft)
      @management_close_url = management_close_url
      @schedule_enabled = schedule_enabled_for_recordable?
      @seo_enabled = seo_enabled_for_recordable?
      @recordable_name = parent_page_name
      @time_zone_options = ActiveSupport::TimeZone.all.map do |zone|
        ["(UTC#{zone.formatted_offset}) #{zone.name}", zone.name]
      end
      @social_image_attachments = @publishable_recording ? direct_image_attachments_for(@publishable_recording) : []
      @reload_page = reload_requested?
    end

    def assign_publishable_success_state
      @publishable_recording = @parent_recording.publishable_child_recording
      @publishable = @publishable_recording.recordable
      @management_close_url = management_close_url
      @recordable_name = parent_page_name
      @public_path = @parent_recording.recordable.respond_to?(:published_url) ? @parent_recording.recordable.published_url : nil
      @public_url = @public_path.present? ? "#{request.protocol}#{request.host_with_port}#{@public_path}" : nil
      @after_publish_signal = success_after_publish_signal
    end

    def parent_page_name
      recordable = @parent_recording.recordable
      recordable.try(:title).presence || recordable.try(:name).presence ||
        @parent_recording.recordable_type.to_s.demodulize.humanize
    end

    def schedule_enabled_for_recordable?
      RecordingStudioPublishable.configuration.schedule_enabled_for(@parent_recording.recordable_type)
    end

    def seo_enabled_for_recordable?
      RecordingStudioPublishable.configuration.seo_enabled_for(@parent_recording.recordable_type)
    end

    def preview_authorized?
      RecordingStudioPublishable.configuration.authorize_preview?(
        recording: @parent_recording,
        actor: current_publishable_actor,
        controller: self
      )
    end

    # A saved publishable child keeps the preview gate above. With no child, the
    # draft still renders, and only for people who pass the management authorizer.
    def recording_to_preview
      child = @parent_recording.publishable_child_recording
      return child if child.present?
      return unless management_authorized?

      PreviewDraft.for(@parent_recording)
    end

    def management_authorized?
      RecordingStudioPublishable.configuration.authorize_management?(
        recording: @parent_recording,
        actor: current_publishable_actor,
        controller: self
      )
    end

    def management_close_url
      RecordingStudioPublishable.configuration.management_close_url_for(
        controller: self,
        recording: @parent_recording
      )
    end

    def direct_image_attachments_for(publishable_recording)
      publishable_recording.recordings_query(
        include_children: true,
        type: "RecordingStudioAttachable::Attachment",
        parent_id: publishable_recording.id,
        recordable_filters: { attachment_kind: "image" }
      ).includes(recordable: [{ file_attachment: :blob }])
    rescue StandardError
      []
    end

    def inline_transition?
      params[:inline].present? || turbo_stream_request?
    end

    def reload_requested?
      RecordingStudioPublishable::Reload.requested?(params, @parent_recording.recordable_type)
    end

    def reload_after_success(previous:, current:, notice:)
      remember_after_publish!(previous, current)
      flash[:notice] = notice if notice.present?

      if turbo_stream_request? || request.headers["Turbo-Frame"].present?
        return render :reload, formats: [:turbo_stream]
      end

      redirect_back(
        fallback_location: inline_fallback_location,
        status: :see_other,
        allow_other_host: false
      )
    end

    def remember_after_publish!(previous, current)
      signal = after_publish_signal(previous, current)
      return unless signal.toast? || signal.modal?

      flash[:publishable_just_published] = "1"
    end

    def reload_transition_notice(previous, current, warnings)
      warning_text = Array(warnings).filter_map { |warning| warning.to_s.presence }
      return warning_text.join("\n") if warning_text.any?

      signal = after_publish_signal(previous, current)
      return if signal.toast? || signal.modal?

      Copy.t("flashes.status_updated")
    end

    def reload_modal_notice(job, previous, current)
      signal = after_publish_signal(previous, current)
      return if signal.toast? || signal.modal?

      job.notice.presence || Copy.t("flashes.saved")
    end

    def turbo_stream_request?
      return true if request.format.symbol == :turbo_stream

      request.get_header("HTTP_ACCEPT").to_s.include?("text/vnd.turbo-stream.html")
    end

    def respond_inline_transition(result, publishable, warnings: [], previous: nil)
      if result.failure? || publishable.blank?
        message = result.error.presence || Copy.t("flashes.update_failed")
        return render_inline_transition(alert: message, status: :unprocessable_entity)
      end

      if reload_requested?
        return reload_after_success(
          previous: previous,
          current: publishable,
          notice: reload_transition_notice(previous, publishable, warnings)
        )
      end

      assign_inline_after_publish!(previous, publishable)
      render_inline_transition(warnings: warnings)
    end

    def render_inline_transition(alert: nil, status: :ok, warnings: [])
      if turbo_stream_request?
        @transition_alert = alert
        @transition_warnings = warnings
        @quick_actions_options = RecordingStudioPublishable::QuickActions::Appearance.options_from_transition_params(params)
        @quick_actions_presenter = quick_actions_presenter_for(@quick_actions_options)
        return render :transition, formats: [:turbo_stream], status: status
      end

      redirect_args = {
        fallback_location: inline_fallback_location,
        alert: alert,
        status: :see_other,
        allow_other_host: false
      }
      redirect_args[:notice] = warnings.join("\n") if warnings.any?
      redirect_back(**redirect_args)
    end

    def quick_actions_presenter_for(options)
      attributes = options.dup
      renderer = attributes.delete(:renderer) || "dropdown"
      name = attributes.delete(:name)
      size = attributes.delete(:size) || :md
      reload = attributes.delete(:reload)

      RecordingStudioPublishable::QuickActions::Presenter.new(
        recording: @parent_recording,
        size: size,
        alert: @transition_alert,
        appearance: RecordingStudioPublishable::QuickActions::Appearance.from(attributes),
        name: name,
        renderer: renderer,
        reload: reload,
        routes: helpers
      )
    end

    def inline_fallback_location
      return main_app.root_path if defined?(main_app) && main_app.respond_to?(:root_path)

      edit_recording_publishable_path(recording_id: @parent_recording.id)
    end

    def redirect_to_edit(notice: nil, alert: nil)
      redirect_to(
        edit_recording_publishable_path(recording_id: @parent_recording.id),
        notice: notice,
        alert: alert,
        status: :see_other
      )
    end

    def redirect_to_job(job, notice: nil, alert: nil)
      redirect_to(
        public_send(RecordingStudioPublishable::PublishJobs.path_method(job), recording_id: @parent_recording.id),
        notice: notice,
        alert: alert,
        status: :see_other
      )
    end

    def redirect_to_publish_success(warnings: [], just_published: false)
      flash[:publishable_success] = true
      flash[:publishable_just_published] = "1" if just_published
      flash[:publishable_warnings] = warnings if warnings.any?
      redirect_to publishable_success_path(recording_id: @parent_recording.id), status: :see_other
    end

    def update_without_section
      previous_publishable = publishable_snapshot
      result = RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: @parent_recording,
        attributes: params.require(:publishable).permit(*capability_publishable_attributes),
        actor: current_publishable_actor
      )

      render_publish_denial(result)
      return if performed?
      return render json: { error: result.error }, status: :unprocessable_entity if result.failure?

      render_json_update(previous_publishable)
    end

    def render_json_update(previous_publishable = nil)
      publishable = @parent_recording.reload.publishable_child_recording&.recordable
      return render json: { error: Copy.t("flashes.not_found") }, status: :unprocessable_entity if publishable.blank?

      render json: {
        status: publishable.published_state? ? "published" : "draft",
        timing_copy: timing_copy_for(publishable),
        scheduled_for_future: publishable.scheduled_for_future?,
        publish_at_input_value: datetime_input_value_for(publishable.publish_at, publishable),
        unpublish_at_input_value: datetime_input_value_for(publishable.unpublish_at, publishable),
        time_zone: publishable.time_zone,
        just_published: RecordingStudioPublishable::AfterPublish.went_live?(
          previous: previous_publishable,
          current: publishable
        )
      }
    end

    def transition_notice(result, warnings: [])
      return unless result.success?

      notice = Copy.t("flashes.status_updated")
      return notice if warnings.empty?

      [notice, *warnings].join("\n")
    end

    def transition_warnings
      RecordingStudioPublishable.warnings_for(recording: @parent_recording, action: params[:transition])
    end

    def transition_alert(result)
      result.failure? ? result.error : nil
    end

    def timing_copy_for(publishable)
      return nil unless publishable.published_state?

      publish_at_time = publishable.publish_at&.in_time_zone(publishable.effective_time_zone)
      return Copy.t("flashes.published_just_now") if publish_at_time.blank?

      if publish_at_time > Time.current
        Copy.t(
          "flashes.scheduled_in",
          distance: helpers.distance_of_time_in_words(Time.current, publish_at_time)
        )
      else
        Copy.t("flashes.published_ago", distance: helpers.time_ago_in_words(publish_at_time))
      end
    end

    def datetime_input_value_for(value, publishable)
      return nil if value.blank?

      value.in_time_zone(publishable.effective_time_zone).strftime("%Y-%m-%dT%H:%M")
    end

    def publishable_snapshot
      @parent_recording.publishable_child_recording&.recordable&.dup
    end

    def assign_inline_after_publish!(previous, current)
      signal = after_publish_signal(previous, current)
      @after_publish_signal = signal
      @after_publish_toast = signal.modal? ? nil : signal.toast_text
      @after_publish_with_transition = true
    end

    def success_after_publish_signal
      return RecordingStudioPublishable::AfterPublish::Signal.none unless flash[:publishable_just_published]
      return RecordingStudioPublishable::AfterPublish::Signal.none unless live_publishable?(@publishable)

      after_publish_config.signal_for(recording: @parent_recording, base_url: request.base_url)
    end

    def after_publish_signal(previous, current)
      return RecordingStudioPublishable::AfterPublish::Signal.none unless went_live?(previous, current)

      @parent_recording.reload
      after_publish_config.signal_for(recording: @parent_recording, base_url: request.base_url)
    end

    def after_publish_config
      RecordingStudioPublishable::AfterPublish.for(@parent_recording.recordable_type)
    end

    def went_live?(previous, current)
      RecordingStudioPublishable::AfterPublish.went_live?(previous: previous, current: current)
    end

    def live_publishable?(publishable)
      RecordingStudioPublishable::AfterPublish.live_publishable?(publishable)
    end

    def publish_success_transition?(previous_publishable, current_publishable)
      return false if current_publishable.blank?
      return false if previous_publishable&.published_state?
      return false unless current_publishable.published_state?
      return false if current_publishable.scheduled_for_future?

      true
    end

    helper_method :publish_job_path, :publishable_screen_modal_id

    def publishable_screen_modal_id
      RecordingStudioPublishable::ScreenModal.from_frame(
        request.headers["Turbo-Frame"],
        screen: @job&.key
      )
    end

    def modal_save?(job)
      publishable_screen_modal_id_for(job.key).present?
    end

    def publishable_screen_modal_id_for(screen)
      RecordingStudioPublishable::ScreenModal.from_frame(
        request.headers["Turbo-Frame"],
        screen: screen
      )
    end

    def modal_save_toast(signal)
      return if signal.modal? && signal.toast?

      signal.toast_text.presence || Copy.t("flashes.saved")
    end

    def render_modal_save(job, previous_publishable)
      @parent_recording.reload
      current = @parent_recording.publishable_child_recording&.recordable
      if reload_requested?
        return reload_after_success(
          previous: previous_publishable,
          current: current,
          notice: reload_modal_notice(job, previous_publishable, current)
        )
      end

      signal = after_publish_signal(previous_publishable, current)
      @modal_id = publishable_screen_modal_id_for(job.key)
      @modal_toast = modal_save_toast(signal)
      @after_publish_signal = signal
      @after_publish_open_after = signal.modal? ? @modal_id : nil
      @after_publish_toast = nil
      @after_publish_with_transition = false
      @transition_warnings = []
      @transition_alert = nil
      @quick_actions_presenter = quick_actions_presenter_for({})
      render :modal_save, formats: [:turbo_stream]
    end

    def render_publish_denial(result, job: nil)
      decision = denied_gate_decision(result)
      return unless decision

      message = RecordingStudioPublishable::PublishGate.message(decision)
      if request.format.json?
        render json: {
          error: { code: denial_code(decision), reason: message },
          just_published: false
        }, status: :forbidden
      elsif job && modal_save?(job)
        render_modal_failure(job, result)
      elsif decision.redirect_to.present?
        redirect_to decision.redirect_to, allow_other_host: true, status: :see_other
      elsif action_name == "transition" && inline_transition?
        render_inline_transition(alert: message, status: :unprocessable_entity)
      else
        render_denied_form(job, message)
      end
    end

    def denied_gate_decision(result)
      decision = result.failure? ? result.value : nil
      return unless decision.is_a?(RecordingStudio::GateDecision) && decision.denied?

      decision
    end

    def denial_code(decision)
      code = decision.code
      return "forbidden" if code.blank?

      code.to_s
    end

    def render_denied_form(job, message)
      flash.now[:alert] = message
      if job && @parent_recording.publishable_child_recording.present?
        assign_publishable_form_state
        @job = job
        render job.key.to_s, status: :unprocessable_entity
      else
        assign_publishable_hub_state
        render :edit, status: :unprocessable_entity
      end
    end

    def render_modal_failure(job, result)
      assign_publishable_form_state
      @job = job
      # The frame draws this alert. A flash would also land in the layout, so the
      # same reason would show again outside the modal.
      @publishable_screen_alert = result.error.presence || Copy.t("flashes.save_failed")
      render job.key.to_s, status: :unprocessable_entity
    end

    def publish_job_path(job)
      public_send(RecordingStudioPublishable::PublishJobs.path_method(job), recording_id: @parent_recording.id)
    end

    # Unsaved stand-in so the public template can render. Nothing is inserted.
    class PreviewDraft
      def self.for(parent_recording)
        publishable = RecordingStudioPublishable::Publishable.new(status: :draft)
        publishable.readonly!
        new(publishable, parent_recording)
      end

      def initialize(recordable, parent_recording)
        @recordable = recordable
        @parent_recording = parent_recording
      end

      attr_reader :recordable, :parent_recording

      def id
        nil
      end

      def blank?
        false
      end
    end
    private_constant :PreviewDraft
  end
end
