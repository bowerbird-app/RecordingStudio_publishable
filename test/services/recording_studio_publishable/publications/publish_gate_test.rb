# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../../../test_helper"
require_relative "../../../dummy/config/environment"
require "rails/test_help"

module RecordingStudioPublishable
  module Services
    module Publishables
      class PublishGateTest < ActiveSupport::TestCase
        GATE = RecordingStudioPublishable::PublishGate::NAME
        CHECK = "publish_gate_test.paid_plan"
        REASON = "Publishing is part of the paid plan."

        setup do
          @actor = User.create!(
            email: "publish-gate-#{SecureRandom.hex(4)}@example.com",
            password: "PublishGatePassword!2026",
            password_confirmation: "PublishGatePassword!2026"
          )
          @root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Gate workspace"))
          @parent = RecordingStudio::Recording.create!(
            recordable: Article.create!(title: "Landing"),
            parent_recording: @root
          )
        end

        teardown do
          RecordingStudio::Gates.unregister(GATE, CHECK)
        end

        test "publish works when no checks are registered" do
          refute RecordingStudio::Gates.registered?(GATE)

          result = publish!

          assert result.success?
          assert @parent.reload.currently_published?
        end

        test "a deny check blocks publish now and leaves the page private" do
          register_denial

          assert_no_difference -> { RecordingStudio::Event.count } do
            assert_no_difference -> { RecordingStudioPublishable::Publishable.count } do
              result = publish!

              assert result.failure?
              assert_equal REASON, result.error
            end
          end

          assert_nil @parent.reload.publishable_child_recording
          refute @parent.currently_published?
        end

        test "a deny check blocks scheduling" do
          register_denial

          assert_no_difference -> { RecordingStudio::Event.count } do
            result = Update.call(
              parent_recording: @parent,
              actor: @actor,
              attributes: { status: "published", publish_at: "2099-06-01T09:00", time_zone: "UTC", slug: "later" }
            )

            assert result.failure?
            assert_equal REASON, result.error
          end

          assert_nil @parent.reload.current_publishable
          refute @parent.currently_published?
        end

        test "a deny check blocks republish and records no event" do
          publish!
          unpublish!
          assert @parent.reload.current_publishable.draft_state?
          register_denial

          assert_no_difference -> { RecordingStudio::Event.count } do
            result = publish!

            assert result.failure?
            assert_equal REASON, result.error
          end

          assert @parent.reload.current_publishable.draft_state?
          assert_nil @parent.current_publishable.publish_at
          refute @parent.currently_published?
        end

        test "a check that raises fails closed and writes nothing" do
          register_check { raise "plan lookup failed" }

          assert_no_difference -> { RecordingStudio::Event.count } do
            assert_no_difference -> { RecordingStudioPublishable::Publishable.count } do
              result = publish!

              assert result.failure?
              assert_equal "This can't go live yet.", result.error
              assert result.value.denied?
            end
          end

          assert_nil @parent.reload.publishable_child_recording
        end

        test "a false check denies with the default message" do
          register_check { false }

          result = publish!

          assert result.failure?
          assert_equal "This can't go live yet.", result.error
          assert_nil result.value.reason
          assert_nil @parent.reload.publishable_child_recording
        end

        test "the check receives the actor and the parent recording" do
          seen = {}
          register_check do |actor:, recording:, **context|
            seen[:actor] = actor
            seen[:recording] = recording
            seen[:status] = context[:status]
            seen[:publish_at] = context[:publish_at]
            false
          end

          publish!

          assert_equal @actor, seen[:actor]
          assert_equal @parent, seen[:recording]
          assert_equal "published", seen[:status]
          assert_kind_of Time, seen[:publish_at]
        end

        test "unpublish still works while a deny check is registered" do
          publish!
          called = false
          register_check do
            called = true
            false
          end

          result = unpublish!

          assert result.success?
          refute called
          assert @parent.reload.current_publishable.draft_state?
          refute @parent.currently_published?
        end

        test "already live content stays live when a deny check is registered" do
          publish!
          publishable = @parent.reload.current_publishable
          publish_at = publishable.publish_at
          register_denial

          again = publish!
          seo = Update.call(
            parent_recording: @parent,
            actor: @actor,
            attributes: { seo_title: "Launch day", social_title: "Share it" }
          )

          assert again.success?
          assert seo.success?
          current = @parent.reload.current_publishable
          assert @parent.currently_published?
          assert_equal publish_at, current.publish_at
          assert_equal "Launch day", current.seo_title
          assert_equal "Share it", current.social_title
        end

        test "changing the go-live time on a live page is denied and the time stays" do
          publish!
          publish_at = @parent.reload.current_publishable.publish_at
          register_denial

          result = Update.call(
            parent_recording: @parent,
            actor: @actor,
            attributes: { status: "published", publish_at: "2099-06-01T09:00", time_zone: "UTC" }
          )

          assert result.failure?
          assert_equal publish_at, @parent.reload.current_publishable.publish_at
          assert @parent.currently_published?
        end

        test "an invalid go-live time is a validation error, not a gate denial" do
          called = false
          register_check do
            called = true
            false
          end

          result = Update.call(
            parent_recording: @parent,
            actor: @actor,
            attributes: { status: "published", publish_at: "nope", time_zone: "UTC" }
          )

          assert result.failure?
          assert_equal "Publish at is invalid", result.error
          refute called
          assert_nil result.value
        end

        private

        def publish!
          Transition.call(parent_recording: @parent, transition: "publish", actor: @actor)
        end

        def unpublish!
          Transition.call(parent_recording: @parent, transition: "unpublish", actor: @actor)
        end

        def register_denial
          register_check do
            RecordingStudio::GateDecision.deny(reason: REASON, code: :paid_plan, redirect_to: "/plans")
          end
        end

        def register_check(&)
          RecordingStudio.register_gate(GATE, CHECK, &)
        end
      end
    end
  end
end
