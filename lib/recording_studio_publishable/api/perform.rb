# frozen_string_literal: true

module RecordingStudioPublishable
  module Api
    module Perform
      Outcome = Data.define(:parent, :child_recording, :publishable, :warnings) do
        def initialize(parent:, child_recording:, publishable:, warnings: [])
          super(
            parent: parent,
            child_recording: child_recording,
            publishable: publishable,
            warnings: Array(warnings).map(&:to_s).freeze
          )
        end
      end

      class Bound
        def initialize(action_name)
          @action_name = action_name
        end

        attr_reader :action_name

        def call(context)
          Perform.apply(context, action_name)
        end
      end

      class << self
        def apply(context, action_name)
          refuse_child!(context, action_name)
          result = call_service(Api::ACTIONS.fetch(action_name), context)
          return success_outcome(context, result, action_name) if result.success?

          raise_publish_denial!(result)
          message = result.error.to_s
          Api.invalid_input!(message, details: failure_details(result, message))
        end

        private

        def call_service(spec, context)
          case spec.fetch(:service)
          when :transition then transition(spec, context)
          when :update then update(context)
          end
        end

        def transition(spec, context)
          RecordingStudioPublishable::Services::Publishables::Transition.call(
            parent_recording: context.recording,
            transition: spec.fetch(:transition),
            actor: context.access_grant&.actor
          )
        end

        def update(context)
          RecordingStudioPublishable::Services::Publishables::Update.call(
            parent_recording: context.recording,
            attributes: context.params,
            actor: context.access_grant&.actor
          )
        end

        def success_outcome(context, result, action_name)
          child = result.value
          parent = context.recording
          Outcome.new(
            parent: parent,
            child_recording: child,
            publishable: child&.recordable,
            warnings: RecordingStudioPublishable.warnings_for(recording: parent, action: action_name)
          )
        end

        def raise_publish_denial!(result)
          decision = result.value
          return unless decision.is_a?(RecordingStudio::GateDecision) && decision.denied?

          raise RecordingStudioApi::AuthorizationError, PublishGate.message(decision)
        end

        def failure_details(result, message)
          errors = result.respond_to?(:errors) ? result.errors : nil
          return errors if errors.is_a?(Array) && !errors.empty?

          [message]
        end

        def refuse_child!(context, action_name)
          return unless publishable_child?(context.recording)

          raise unsupported_action_error, child_message(action_name)
        end

        def publishable_child?(recording)
          recording.recordable_type == RecordingStudioPublishable::Publishable.name
        end

        def child_message(action_name)
          "#{action_name} applies to the parent recording, not the publishable child"
        end

        def unsupported_action_error
          if defined?(RecordingStudioApi::UnsupportedActionError)
            RecordingStudioApi::UnsupportedActionError
          else
            StandardError
          end
        end
      end
    end
  end
end
