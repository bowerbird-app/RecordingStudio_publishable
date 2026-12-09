# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../../../test_helper"
require_relative "../../../dummy/config/environment"
require "rails/test_help"

module RecordingStudioPublishable
  module Services
    module Publishables
      class UpdateTest < ActiveSupport::TestCase
        setup do
          @root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Workspace"))
          @parent_recording = RecordingStudio::Recording.create!(recordable: Article.create!(title: "Landing"),
                                                                 parent_recording: @root)
        end

        test "stores canonical_url, meta_robots, and search description on pages" do
          page = Page.create!(title: "SEO page")
          parent_recording = RecordingStudio::Recording.create!(recordable: page, parent_recording: @root)

          result = Update.call(
            parent_recording: parent_recording,
            attributes: {
              slug: "seo-page",
              status: "published",
              canonical_url: "https://example.test/seo-page",
              meta_robots: "noindex,follow",
              seo_title: "Search title",
              seo_description: "Search description for this page."
            }
          )

          assert result.success?
          publishable = result.value.recordable
          assert_equal "https://example.test/seo-page", publishable.canonical_url
          assert_equal "noindex,follow", publishable.meta_robots
          assert publishable.noindex?
          assert_equal "Search title", publishable.seo_title
          assert_equal "Search description for this page.", publishable.seo_description
        end

        test "blank canonical_url clears the override" do
          result = Update.call(
            parent_recording: @parent_recording,
            attributes: {
              slug: "landing-page",
              status: "published",
              canonical_url: "https://example.test/landing-page"
            }
          )
          assert result.success?

          cleared = Update.call(
            parent_recording: @parent_recording,
            attributes: {
              slug: "landing-page",
              status: "published",
              canonical_url: ""
            }
          )

          assert cleared.success?
          assert_nil cleared.value.recordable.canonical_url
        end

        test "persists a spaced slug as the cleaned url slug" do
          result = Update.call(
            parent_recording: @parent_recording,
            attributes: { slug: "My Slug" }
          )

          assert result.success?
          assert_equal "my-slug", stored_slug(result)
        end

        test "persists a punctuated slug as the cleaned url slug" do
          result = Update.call(
            parent_recording: @parent_recording,
            attributes: { slug: "Bad Slug!!" }
          )

          assert result.success?
          assert_equal "bad-slug", stored_slug(result)
        end

        test "creates a revised publishable recordable with provided attributes" do
          result = Update.call(
            parent_recording: @parent_recording,
            attributes: {
              slug: "landing-page",
              status: "published",
              seo_title: "Landing page",
              canonical_url: "https://example.test/landing-page"
            }
          )

          assert result.success?
          publishable = result.value.recordable
          assert_equal "landing-page", publishable.slug
          assert_equal "published", publishable.status
          assert_equal "Landing page", publishable.seo_title
          assert_equal "https://example.test/landing-page", publishable.canonical_url
          assert publishable.published?
        end

        test "stores publish timestamps in utc and respects the configured display zone" do
          original_time_zone = RecordingStudioPublishable.configuration.default_time_zone
          RecordingStudioPublishable.configuration.default_time_zone = "Pacific Time (US & Canada)"

          freeze_time do
            future_publish_at = 2.days.from_now.in_time_zone("Pacific Time (US & Canada)").strftime("%Y-%m-%d %H:%M")

            result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page",
                status: "published",
                publish_at: future_publish_at,
                time_zone: "Pacific Time (US & Canada)"
              }
            )

            assert result.success?
            publishable = result.value.recordable

            assert_equal "Pacific Time (US & Canada)", publishable.effective_time_zone
            assert_equal "UTC", publishable.publish_at.time_zone.name
            assert publishable.scheduled_for_future?
          end
        ensure
          RecordingStudioPublishable.configuration.default_time_zone = original_time_zone
        end

        test "published status with no publish_at sets publish_at now" do
          freeze_time do
            result = Update.call(
              parent_recording: @parent_recording,
              attributes: { slug: "landing-page", status: "published" }
            )

            assert result.success?
            publishable = result.value.reload.recordable
            assert_equal "published", publishable.status
            assert_in_delta Time.current.to_f, publishable.publish_at.to_f, 1.0
            assert_nil publishable.unpublish_at
          end
        end

        test "published status with a past publish_at preserves the provided time" do
          freeze_time do
            past_publish_at = 1.hour.ago.utc.strftime("%Y-%m-%dT%H:%M")

            result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page",
                status: "published",
                publish_at: past_publish_at,
                time_zone: "UTC"
              }
            )

            assert result.success?
            publishable = result.value.recordable
            assert_equal "published", publishable.status
            assert_equal Time.zone.parse(past_publish_at).utc.to_i, publishable.publish_at.to_i
            assert_nil publishable.unpublish_at
          end
        end

        test "published update preserves existing past publish_at when publish_at is omitted" do
          freeze_time do
            initial_publish_at = 7.hours.ago

            create_result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page",
                status: "published",
                publish_at: initial_publish_at.utc.strftime("%Y-%m-%dT%H:%M"),
                time_zone: "UTC"
              }
            )
            assert create_result.success?

            update_result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page-updated",
                status: "published",
                time_zone: "UTC"
              }
            )

            assert update_result.success?
            publishable = update_result.value.recordable
            assert_equal "published", publishable.status
            assert_equal initial_publish_at.change(sec: 0).to_i, publishable.publish_at.to_i
          end
        end

        test "published update with cleared publish_at sets publish_at now" do
          freeze_time do
            initial_publish_at = 7.hours.ago

            create_result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page",
                status: "published",
                publish_at: initial_publish_at.utc.strftime("%Y-%m-%dT%H:%M"),
                time_zone: "UTC"
              }
            )
            assert create_result.success?

            update_result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page-updated",
                status: "published",
                publish_at: "",
                time_zone: "UTC"
              }
            )

            assert update_result.success?
            publishable = update_result.value.recordable
            assert_equal "published", publishable.status
            assert_in_delta Time.current.to_f, publishable.publish_at.to_f, 1.0
          end
        end

        test "draft status clears publish timestamps" do
          freeze_time do
            result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page",
                status: "draft",
                publish_at: 1.hour.ago,
                unpublish_at: 1.hour.from_now
              }
            )

            assert result.success?
            publishable = result.value.recordable
            assert_equal "draft", publishable.status
            assert_nil publishable.publish_at
            assert_nil publishable.unpublish_at
            refute publishable.currently_published?
          end
        end

        test "published status preserves an explicit future publish_at and an explicit later unpublish_at" do
          freeze_time do
            result = Update.call(
              parent_recording: @parent_recording,
              attributes: {
                slug: "landing-page",
                status: "published",
                publish_at: 1.day.from_now,
                unpublish_at: 2.days.from_now
              }
            )

            assert result.success?
            publishable = result.value.recordable
            assert_equal "published", publishable.status
            assert publishable.publish_at.future?
            assert publishable.unpublish_at.future?
            assert publishable.publish_at < publishable.unpublish_at
          end
        end

        test "draft state clears publish_at and does not become live" do
          future_publish_at = "2099-05-20 09:00"

          result = Update.call(
            parent_recording: @parent_recording,
            attributes: {
              slug: "landing-page",
              status: "draft",
              publish_at: future_publish_at
            }
          )

          assert result.success?
          publishable = result.value.recordable
          assert_equal "draft", publishable.status
          assert_nil publishable.publish_at
          refute publishable.currently_published?
        end

        test "returns a failure when publish_at is invalid" do
          result = Update.call(
            parent_recording: @parent_recording,
            attributes: { slug: "landing-page", publish_at: "not-a-time" }
          )

          assert result.failure?
          assert_equal "Publish at is invalid", result.error
        end

        test "stores the selected social image attachment recording" do
          publishable_recording = Update.call(
            parent_recording: @parent_recording,
            attributes: { slug: "landing-page" }
          ).value!
          attachment_recording = create_attachment_recording(parent_recording: publishable_recording)

          result = Update.call(
            parent_recording: @parent_recording,
            attributes: {
              slug: "landing-page",
              social_image_attachment_recording_id: attachment_recording.id
            }
          )

          assert result.success?
          assert_equal attachment_recording.id, result.value.recordable.social_image_attachment_recording_id
        end

        test "logs a rescued exception and returns a failure" do
          error = RuntimeError.new("storage offline")
          error.set_backtrace(["update.rb:28:in `perform'", "base_service.rb:90:in `run'"])
          log = StringIO.new
          previous_logger = Rails.logger
          Rails.logger = ActiveSupport::Logger.new(log)

          result = with_revise_raising(error) do
            Update.call(
              parent_recording: @parent_recording,
              attributes: { slug: "landing-page", status: "published" }
            )
          end

          assert result.failure?
          assert_equal "Couldn't publish. Please try again.", result.error
          assert_includes log.string, "RuntimeError"
          assert_includes log.string, "storage offline"
          refute_includes result.error, "storage offline"
          assert_includes log.string, "update.rb:28"
          assert_includes log.string, "base_service.rb:90"
        ensure
          Rails.logger = previous_logger
        end

        test "returns a failure when the selected social image is not a direct attachment child" do
          Update.call(parent_recording: @parent_recording, attributes: { slug: "landing-page" }).value!

          result = Update.call(
            parent_recording: @parent_recording,
            attributes: { slug: "landing-page", social_image_attachment_recording_id: SecureRandom.uuid }
          )

          assert result.failure?
          assert_equal "Social image is invalid", result.error
        end

        private

        def with_revise_raising(error)
          RecordingStudio::Recording.class_eval do
            alias_method :revise_before_failure_test, :revise
            define_method(:revise) { |*_args, **_kwargs, &_block| raise error }
          end
          yield
        ensure
          RecordingStudio::Recording.class_eval do
            alias_method :revise, :revise_before_failure_test
            remove_method :revise_before_failure_test
          end
        end

        def stored_slug(result)
          RecordingStudioPublishable::Publishable.where(id: result.value.recordable.id).pick(:slug)
        end

        def create_attachment_recording(parent_recording:)
          blob = ActiveStorage::Blob.create_and_upload!(
            io: StringIO.new("image-bytes"),
            filename: "hero.png",
            content_type: "image/png"
          )
          attachment = RecordingStudioAttachable::Attachment.build_from_blob(blob: blob, name: "Hero image")
          attachment.save!

          RecordingStudio::Recording.create!(recordable: attachment, parent_recording: parent_recording)
        end
      end
    end
  end
end
