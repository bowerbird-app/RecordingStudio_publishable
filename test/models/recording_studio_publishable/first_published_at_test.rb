# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../../test_helper"
require_relative "../../dummy/config/environment"
require "rails/test_help"

module RecordingStudioPublishable
  class FirstPublishedAtTest < ActiveSupport::TestCase
    setup do
      @root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Workspace"))
      @parent = RecordingStudio::Recording.create!(
        recordable: Page.create!(title: "Landing"),
        parent_recording: @root
      )
    end

    test "first publish sets first_published_at and later writes keep it" do
      freeze_time do
        publish
        original = current.first_published_at

        assert_equal current.publish_at.to_i, original.to_i
        assert_equal original.iso8601, @parent.publishable_public_read[:first_published_at]

        unpublish
        unpublished = current

        assert_equal "draft", unpublished.status
        assert_nil unpublished.publish_at
        assert_equal original.to_i, unpublished.first_published_at.to_i
        assert_equal original.iso8601, @parent.publishable_public_read[:first_published_at]

        travel 2.days
        publish
        republished = current

        assert republished.currently_published?
        assert_equal original.to_i, republished.first_published_at.to_i
        refute_equal republished.publish_at.to_i, republished.first_published_at.to_i

        update(slug: "renamed", status: "published")
        edited = current

        assert_equal "renamed", edited.slug
        assert_equal original.to_i, edited.first_published_at.to_i

        update(
          status: "published",
          publish_at: 3.days.from_now.iso8601,
          time_zone: "UTC",
          first_published_at: 10.years.ago.iso8601
        )
        rescheduled = current

        assert rescheduled.scheduled_for_future?
        assert_equal original.to_i, rescheduled.first_published_at.to_i
      end
    end

    test "a draft never sets first_published_at" do
      update(slug: "notes", status: "draft", first_published_at: Time.current.iso8601)

      assert_equal "draft", current.status
      assert_nil current.first_published_at
      assert_nil @parent.publishable_public_read[:first_published_at]

      draft = Publishable.create!(status: :draft, slug: "loose-draft")

      assert_nil draft.reload.first_published_at
    end

    test "scheduled publish sets first_published_at when the go-live job runs" do
      freeze_time do
        publish_at = 2.days.from_now.change(usec: 0)
        update(slug: "later", status: "published", publish_at: publish_at.iso8601, time_zone: "UTC")
        scheduled = current

        assert scheduled.scheduled_for_future?
        assert_nil scheduled.first_published_at

        stored = scheduled.publish_at
        update(publish_at: 4.days.from_now.iso8601, time_zone: "UTC", status: "published")

        assert_nil current.first_published_at

        travel_to stored
        WindowTransitionJob.perform_now(@parent.id, "publish", stored.iso8601)

        assert_nil current.first_published_at

        go_live = current.publish_at
        travel_to go_live
        WindowTransitionJob.perform_now(@parent.id, "publish", go_live.iso8601)
        live = current

        assert live.currently_published?
        assert_equal go_live.to_i, live.first_published_at.to_i
      end
    end

    test "a published row with a blank publish_at uses the current time" do
      freeze_time do
        row = Publishable.create!(status: :published, slug: "live-now")

        assert_equal Time.current.to_i, row.reload.first_published_at.to_i
      end
    end

    test "a published row with a past publish_at keeps that time" do
      past = 3.hours.ago.change(usec: 0)
      row = Publishable.create!(status: :published, publish_at: past, slug: "backdated")

      assert_equal past.to_i, row.reload.first_published_at.to_i
      assert_equal past.to_i, row.publish_at.to_i
    end

    test "first_published_at is output on the snapshot and not an update field" do
      schema = Api::PublishableSnapshot.schema_properties.fetch(:first_published_at)

      assert_equal "date-time", schema[:format]
      assert_equal true, schema[:nullable]
      refute Api::PublishableSnapshot::FIELDS.key?(:first_published_at)
    end

    private

    def current
      @parent.reload.current_publishable
    end

    def publish
      Services::Publishables::Transition.call(parent_recording: @parent, transition: "publish")
    end

    def unpublish
      Services::Publishables::Transition.call(parent_recording: @parent, transition: "unpublish")
    end

    def update(**attributes)
      Services::Publishables::Update.call(parent_recording: @parent, attributes: attributes)
    end
  end
end
