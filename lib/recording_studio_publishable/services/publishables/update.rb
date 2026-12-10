# frozen_string_literal: true

module RecordingStudioPublishable
  module Services
    module Publishables
      class Update < ::RecordingStudio::Services::BaseService
        def initialize(parent_recording:, attributes:, actor: nil)
          @parent_recording = parent_recording
          @attributes = attributes.to_h.symbolize_keys
          @actor = actor
        end

        private

        attr_reader :parent_recording, :attributes, :actor

        def perform
          denial = publish_denial
          return denial if denial

          previous = LifecycleNotifications.snapshot_for(parent_recording)
          ensure_result = EnsureChild.call(parent_recording: parent_recording, actor: actor)
          return ensure_result if ensure_result.failure?

          publishable_recording = ensure_result.value
          validated_attributes = validated_attributes_result(publishable_recording)
          return validated_attributes if validated_attributes.failure?

          root_recording = publishable_recording.root_recording || parent_recording.root_recording || parent_recording

          updated_recording = root_recording.revise(
            publishable_recording,
            actor: actor,
            metadata: { source: "recording_studio_publishable.update" }
          ) do |publishable|
            assign_attributes(publishable, validated_attributes.value)
          end

          persist_publishable_attributes!(updated_recording.recordable, validated_attributes.value)
          emit_lifecycle_notifications!(previous)

          success(updated_recording)
        rescue StandardError => e
          log_rescued_error(e)
          failure(Copy.t("flashes.publish_failed"))
        ensure
          RecordingStudioPublishable::Reads.clear!
        end

        def emit_lifecycle_notifications!(previous)
          parent_recording.reload
          LifecycleNotifications.after_write!(
            parent_recording: parent_recording,
            previous: previous,
            actor: actor,
            source: "write"
          )
        end

        def service_args
          { parent_recording_id: parent_recording&.id, attributes: attributes }
        end

        def log_rescued_error(error)
          trace = Array(error.backtrace).first(8).join("\n")
          Rails.logger.error(
            "[RecordingStudioPublishable::Services::Publishables::Update] #{error.class}: #{error.message}\n#{trace}"
          )
        end

        def assign_attributes(publishable, validated_attributes)
          normalized_attributes = validated_attributes.to_h.symbolize_keys

          permitted_attributes.each do |attribute|
            next unless normalized_attributes.key?(attribute)

            publishable.public_send("#{attribute}=", normalized_attributes[attribute])
          end

          publishable.slug = Publishable.clean_slug(
            publishable.slug,
            parent_recording_id: parent_recording.id
          )
        end

        def permitted_attributes
          attributes = %i[
            status social_title social_description social_image_attachment_recording_id slug
          ]

          attributes.concat(%i[publish_at unpublish_at time_zone]) if schedule_enabled_for_recordable?

          attributes.concat(%i[canonical_url meta_robots])
          attributes.concat(%i[seo_title seo_description]) if seo_enabled_for_recordable?

          attributes
        end

        def schedule_enabled_for_recordable?
          RecordingStudioPublishable.configuration.schedule_enabled_for(parent_recording.recordable_type)
        end

        def seo_enabled_for_recordable?
          RecordingStudioPublishable.configuration.seo_enabled_for(parent_recording.recordable_type)
        end

        def validated_attributes_result(publishable_recording)
          validated = {}

          permitted_attributes.each do |attribute|
            next unless attributes.key?(attribute)

            normalized = normalized_value(attribute, attributes[attribute])
            return failure(Copy.attribute_invalid(attribute)) if normalized == :invalid

            validated[attribute] = normalized
          end

          if validated.key?(:social_image_attachment_recording_id)
            social_image_recording = validated_social_image_recording(
              validated[:social_image_attachment_recording_id],
              publishable_recording
            )
            return failure(Copy.t("errors.social_image_invalid")) if social_image_recording == :invalid

            validated[:social_image_attachment_recording_id] = social_image_recording&.id
          end

          apply_publish_state_side_effects(validated)

          success(validated)
        end

        def normalized_value(attribute, value)
          return parsed_time(value, attributes[:time_zone]) if %i[publish_at unpublish_at].include?(attribute)
          return value.presence if %i[seo_description social_description canonical_url meta_robots
                                      social_title].include?(attribute)
          return value.presence if attribute == :social_image_attachment_recording_id

          value.presence || value
        end

        def validated_social_image_recording(value, publishable_recording)
          return nil if value.blank?

          direct_image_attachments_for(publishable_recording).find_by(id: value) || :invalid
        rescue StandardError
          :invalid
        end

        def direct_image_attachments_for(publishable_recording)
          publishable_recording.recordings_query(
            include_children: true,
            type: "RecordingStudioAttachable::Attachment",
            parent_id: publishable_recording.id,
            recordable_filters: { attachment_kind: "image" }
          )
        end

        def parsed_time(value, time_zone)
          return nil if value.blank?

          zone_name = time_zone.presence || parent_recording.current_publishable&.time_zone.presence ||
                      RecordingStudioPublishable.configuration.default_time_zone
          zone = ActiveSupport::TimeZone[zone_name] || ActiveSupport::TimeZone["UTC"]
          parsed = zone.parse(value.to_s)
          parsed ? parsed.utc : :invalid
        rescue StandardError
          :invalid
        end

        def apply_publish_state_side_effects(validated)
          status = status_from(validated)
          return if status.blank?

          validated[:status] = status

          if status == "published"
            validated[:unpublish_at] = nil unless attributes.key?(:unpublish_at)
            publish_at_submitted = attributes.key?(:publish_at)
            publish_at_cleared = publish_at_submitted && attributes[:publish_at].to_s.strip.empty?

            if publish_at_cleared
              # User explicitly cleared publish_at, so publish immediately.
              validated[:publish_at] = Time.current
            elsif validated[:publish_at].blank?
              # publish_at omitted from payload; preserve current value when present.
              validated[:publish_at] = parent_recording.current_publishable&.publish_at || Time.current
            end
            return
          end

          validated[:publish_at] = nil
          validated[:unpublish_at] = nil
        end

        # Normalize UI/API status input to the two persisted enum values.
        # We treat "scheduled" as "published" with a future publish_at.
        def status_from(validated)
          raw = validated[:status].to_s.strip.downcase

          return "draft" if raw == "draft"
          return "published" if %w[published scheduled].include?(raw)

          nil
        end

        def publish_denial
          change = publish_change
          return if change.nil?

          decision = PublishGate.denial(
            parent_recording: parent_recording,
            actor: actor,
            status: change.fetch(:status),
            publish_at: change.fetch(:publish_at)
          )
          return if decision.nil?

          failure(PublishGate.message(decision), value: decision)
        end

        def publish_change
          return if drafting?

          status = intended_status
          publish_at = intended_publish_at(status)
          return if publish_at == :invalid
          return unless gates_publish?(status, publish_at)

          { status: status, publish_at: publish_at }
        end

        def drafting?
          attributes[:status].to_s.strip.downcase == "draft"
        end

        def intended_status
          raw = attributes[:status].to_s.strip.downcase
          return "draft" if raw == "draft"
          return "published" if %w[published scheduled].include?(raw)

          current_publishable&.status.to_s.presence || "draft"
        end

        def intended_publish_at(status)
          if schedule_time_submitted?
            parsed = parsed_time(attributes[:publish_at], attributes[:time_zone])
            return parsed if parsed == :invalid
            return Time.current if status == "published" && attributes[:publish_at].to_s.strip.empty?

            return parsed
          end

          kept = current_publishable&.publish_at
          return kept if kept.present? && status == "published"
          return Time.current if status == "published"

          kept
        end

        def gates_publish?(status, publish_at)
          becoming_published = status == "published" && !current_publishable&.published_state?
          time_changed = !same_instant?(current_publishable&.publish_at, publish_at)
          time_changed &&= status == "published" || schedule_time_submitted?

          becoming_published || time_changed
        end

        def schedule_time_submitted?
          schedule_enabled_for_recordable? && attributes.key?(:publish_at)
        end

        def same_instant?(left, right)
          return true if left.blank? && right.blank?
          return false if left.blank? || right.blank?

          left.to_time.utc.to_i == right.to_time.utc.to_i
        end

        def current_publishable
          return @current_publishable if defined?(@current_publishable)

          @current_publishable = parent_recording.current_publishable
        end

        def persist_publishable_attributes!(publishable, validated_attributes)
          return unless publishable&.persisted?

          persisted_attributes = validated_attributes.slice(*permitted_attributes)
          if persisted_attributes.key?(:slug)
            persisted_attributes[:slug] = Publishable.clean_slug(
              persisted_attributes[:slug],
              parent_recording_id: parent_recording.id
            )
          end
          persisted_attributes[:updated_at] = Time.current if publishable.respond_to?(:updated_at)

          return unless persisted_attributes.present?

          publishable.class.unscoped.where(id: publishable.id).update_all(persisted_attributes)
        end
      end
    end
  end
end
