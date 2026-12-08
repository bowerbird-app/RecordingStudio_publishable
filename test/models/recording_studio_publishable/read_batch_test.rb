# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../../test_helper"
require_relative "../../dummy/config/environment"
require "rails/test_help"

module RecordingStudioPublishable
  class ReadBatchTest < ActiveSupport::TestCase
    setup do
      @root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Read batch workspace"))
      Reads.clear!
    end

    test "sitemap shaped reads stay flat as the set grows" do
      small = sitemap_queries(8)
      large = sitemap_queries(27)

      assert_equal small[:parent_one], 0
      assert_equal large[:parent_one], 0
      assert_equal small[:child_one], 0
      assert_equal large[:child_one], 0
      assert_equal small[:currently_published_exists], 0
      assert_equal large[:currently_published_exists], 0
      assert_equal small[:publishable_by_id], 0
      assert_equal large[:publishable_by_id], 0
      assert_equal 2, large[:parent_batch]
      assert_equal 1, large[:child_batch]
      assert_equal 1, large[:published_exists]
      assert_equal 1, large[:publishable_in]
      assert_equal 1, large[:indexable_load]
      assert_equal small[:parent_batch], large[:parent_batch]
      assert_equal small[:child_batch], large[:child_batch]
      assert_equal small[:published_exists], large[:published_exists]
      assert_equal small[:publishable_in], large[:publishable_in]
      assert_equal small[:indexable_load], large[:indexable_load]
    end

    test "public page shaped reads stay flat as the kit count grows" do
      small = public_queries(4)
      large = public_queries(8)

      assert_equal large[:parent_one], 0
      assert_equal large[:child_one], 0
      assert_equal large[:currently_published_exists], 0
      assert_equal large[:publishable_by_id], 0
      assert_equal 1, large[:parent_batch]
      assert_equal 1, large[:child_batch]
      assert_equal 1, large[:published_exists]
      assert_equal 1, large[:publishable_in]
      assert_equal small.except(:other), large.except(:other)
    end

    test "batched published state urls and ordering match the scopes" do
      live = publish_page("live", status: "published", slug: "live-page")
      draft = publish_page("draft", status: "draft", slug: "draft-page")
      future = publish_page(
        "future",
        status: "published",
        slug: "future-page",
        publish_at: 2.hours.from_now
      )
      pages = Page.where(id: [live, draft, future].map { |entry| entry[:page].id }).order(:id).to_a

      assert_equal Page.published.where(id: pages.map(&:id)).ids.sort, pages.select(&:published?).map(&:id).sort
      assert_equal "/published/#{live[:recording].publishable_child_recording.id}/live-page", live[:page].published_url
      assert_nil draft[:page].published_url
      assert_nil future[:page].published_url

      recordings = [live, draft, future].map { |entry| entry[:recording].reload }
      expected = RecordingStudio::Recording.currently_published.where(id: recordings.map(&:id)).ids.sort
      assert_equal expected, recordings.select(&:currently_published?).map(&:id).sort
      assert_equal [live[:recording].id], expected
    end

    test "the newest kept parent still wins inside a batched read" do
      older = publish_page("older", status: "published", slug: "older-live", canonical_url: "https://press.example/older")
      newer = add_parent(older[:page], status: "draft", slug: "newer-draft")
      other = publish_page("other", status: "published", slug: "other-live")
      older[:recording].update_columns(created_at: 3.days.ago)
      Page.where(id: [older[:page].id, other[:page].id]).to_a

      refute older[:page].published?
      assert_nil older[:page].published_url
      assert other[:page].published?
      assert_equal "/published/#{other[:recording].reload.publishable_child_recording.id}/other-live",
                   other[:page].published_url
      assert older[:recording].reload.currently_published?
      refute newer[:recording].reload.currently_published?
    end

    test "a tied created_at uses the higher recording id as the newest parent" do
      page = Page.create!(title: "Tied batch")
      first = RecordingStudio::Recording.create!(recordable: page, parent_recording: @root)
      second = RecordingStudio::Recording.create!(recordable: page, parent_recording: @root)
      high_id = RecordingStudio::Recording.where(id: [first.id, second.id]).order(id: :desc).pick(:id)
      high = high_id == first.id ? first : second
      low = high == first ? second : first
      publish_on(low, status: "published", slug: "tied-low")
      publish_on(high, status: "draft", slug: "tied-high")
      stamp = 4.days.ago
      low.update_columns(created_at: stamp)
      high.update_columns(created_at: stamp)
      other = publish_page("tied-other", status: "published", slug: "tied-other")
      Page.where(id: [page.id, other[:page].id]).to_a

      refute page.published?
      assert_nil page.published_url
      assert low.reload.currently_published?
      refute high.reload.currently_published?
    end

    test "publish and unpublish on a loaded set update that object's url and published state" do
      first = publish_page("held", status: "published", slug: "held-batch")
      second = publish_page("neighbor", status: "published", slug: "neighbor-batch")
      pages = Page.where(id: [first[:page].id, second[:page].id]).to_a
      held = pages.find { |page| page.id == first[:page].id }
      neighbor = pages.find { |page| page.id == second[:page].id }
      expected = "/published/#{first[:recording].publishable_child_recording.id}/held-batch"

      assert_equal expected, held.published_url
      assert held.published?

      RecordingStudioPublishable::Services::Publishables::Transition.call(
        parent_recording: first[:recording],
        transition: "unpublish"
      ).value!

      assert_nil held.published_url
      refute held.published?
      assert neighbor.published?
      assert_equal "/published/#{second[:recording].reload.publishable_child_recording.id}/neighbor-batch",
                   neighbor.published_url

      RecordingStudioPublishable::Services::Publishables::Transition.call(
        parent_recording: first[:recording],
        transition: "publish"
      ).value!

      assert_equal expected, held.published_url
      assert held.published?
    end

    test "a batched url follows the publish window as time moves" do
      expiry = 2.hours.from_now.change(usec: 0)
      first = publish_page(
        "expiring",
        status: "published",
        slug: "expiring-batch",
        publish_at: 1.hour.ago,
        unpublish_at: expiry
      )
      second = publish_page("steady", status: "published", slug: "steady-batch")
      pages = Page.where(id: [first[:page].id, second[:page].id]).to_a
      expiring = pages.find { |page| page.id == first[:page].id }
      steady = pages.find { |page| page.id == second[:page].id }
      expected = "/published/#{first[:recording].publishable_child_recording.id}/expiring-batch"

      assert_equal expected, expiring.published_url
      assert expiring.published?

      travel_to expiry do
        assert_nil expiring.published_url
        refute expiring.published?
        assert steady.published?
      end

      travel_to expiry - 1.minute do
        assert_equal expected, expiring.published_url
        assert expiring.published?
      end
    end

    test "an unrecognized recording filter still matches the published scope" do
      live = publish_page("filtered", status: "published", slug: "filtered-batch")
      draft = publish_page("filtered-draft", status: "draft", slug: "filtered-draft")
      ids = [live, draft].map { |entry| entry[:recording].id }
      RecordingStudio::Recording.where(id: ids).to_a
      RecordingStudio.register_recording_filter(
        :custom_kept,
        sql: ->(table) { "#{table}.id IS NOT NULL" }
      ) { |recordings| recordings.where.not(id: nil) }

      pages = [live[:page], draft[:page]]
      recordings = [live[:recording], draft[:recording]]

      assert_equal Page.published.where(id: pages.map(&:id)).ids.sort, pages.select(&:published?).map(&:id).sort
      expected = RecordingStudio::Recording.currently_published.where(id: ids).ids.sort
      assert_equal expected, recordings.select(&:currently_published?).map(&:id).sort
    ensure
      RecordingStudio.unregister_recording_filter(:custom_kept)
    end

    test "trashing the parent or the child after a batched read hides the url" do
      first = publish_page("trash-me", status: "published", slug: "trash-batch")
      second = publish_page("keep-me", status: "published", slug: "keep-batch")
      pages = Page.where(id: [first[:page].id, second[:page].id]).to_a
      held = pages.find { |page| page.id == first[:page].id }
      child = first[:recording].publishable_child_recording

      assert held.published_url.present?

      RecordingStudio::Recording.where(id: first[:recording].id).update_all(trashed_at: Time.current)
      first[:recording].reload

      assert_nil held.published_url
      refute held.published?
      refute first[:recording].currently_published?

      RecordingStudio::Recording.where(id: first[:recording].id).update_all(trashed_at: nil)
      first[:recording].reload

      assert held.published_url.present?

      RecordingStudio::Recording.where(id: child.id).update_all(trashed_at: Time.current)
      first[:recording].reload

      assert_nil held.published_url
      refute first[:recording].currently_published?
    end

    private

    def sitemap_queries(count)
      entries = Array.new(count) do |index|
        publish_page("sitemap-#{count}-#{index}", status: "published", slug: "sitemap-#{count}-#{index}")
      end
      Reads.clear!
      during_one_publish_second do
        count_queries do
          recordables = Page.indexable.where(id: entries.map { |entry| entry[:page].id }).to_a
          recordings = recordings_for(recordables)
          recordables.each do |recordable|
            recordable.indexable_url
            recordable.current_publishable_for_index
          end
          recordings.each_value do |recording|
            recording.currently_published?
            recording.publishable_public_path
          end
        end
      end
    end

    def public_queries(kit_count)
      center = publish_page("center-#{kit_count}", status: "published", slug: "center-#{kit_count}")
      kits = Array.new(kit_count) do |index|
        publish_page(
          "kit-#{kit_count}-#{index}",
          status: "published",
          slug: "kit-#{kit_count}-#{index}",
          parent: center[:recording]
        )
      end
      ids = ([center] + kits).map { |entry| entry[:recording].id }
      Reads.clear!
      during_one_publish_second do
        count_queries do
          loaded = RecordingStudio::Recording.where(id: ids).includes(:recordable).to_a
          loaded.each do |recording|
            4.times do
              recording.publishable_public_path
              recording.currently_published?
            end
            recording.current_publishable
            recording.recordable.published_url
            recording.recordable.published? if recording.equal?(loaded.first)
          end
        end
      end
    end

    # Membership notes last for one wall-clock second. Hold this instant still,
    # microseconds included, so a slow count stays one query and a row published
    # during this second is not treated as future.
    def during_one_publish_second(&)
      travel_to(Time.current, with_usec: true, &)
    end

    def recordings_for(recordables)
      scope = RecordingStudio::Recording.where(recordable_type: "Page", recordable_id: recordables.map(&:id))
      scope = scope.where(trashed_at: nil).order(:created_at, :id)
      scope.each_with_object({}) do |recording, map|
        map[recording.recordable_id] = recording
      end
    end

    def publish_page(title, parent: @root, **attributes)
      page = Page.create!(title: title)
      recording = RecordingStudio::Recording.create!(recordable: page, parent_recording: parent)
      publish_on(recording, **attributes)
      { page: page, recording: recording }
    end

    def add_parent(page, **attributes)
      recording = RecordingStudio::Recording.create!(recordable: page, parent_recording: @root)
      publish_on(recording, **attributes)
      { page: page, recording: recording }
    end

    def publish_on(recording, **attributes)
      result = RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: recording,
        attributes: attributes
      )
      flunk(result.inspect) unless result.success?

      result.value!
    end

    def count_queries(&block)
      counts = Hash.new(0)
      callback = lambda do |_name, _start, _finish, _id, payload|
        sql = payload[:sql].to_s
        next if payload[:name] == "SCHEMA"
        next if sql.match?(/\A(?:BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)/i)

        counts[shape(sql)] += 1
      end
      ActiveRecord::Base.cache do
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &block)
      end
      counts
    end

    def shape(sql)
      text = sql.squish
      lateral_shape(text) || record_shape(text) || :other
    end

    def lateral_shape(text)
      return unless text.include?("LATERAL")
      return :indexable_load if text.include?('"pages".*')
      return :published_exists if text.include?("pages")

      :currently_published_exists
    end

    def record_shape(text)
      return publishable_shape(text) if text.include?("recording_studio_publishable_publishables")
      return child_shape(text) if text.include?("parent_recording_id")
      return parent_shape(text) if text.include?("recordable_id") && text.include?("recordable_type")

      nil
    end

    def child_shape(text)
      return :child_batch if text.include?('parent_recording_id" IN')
      return :child_one if text.include?('parent_recording_id" =')

      nil
    end

    def parent_shape(text)
      return :parent_batch if text.include?('recordable_id" IN')

      :parent_one
    end

    def publishable_shape(text)
      text.include?(" IN ") ? :publishable_in : :publishable_by_id
    end
  end
end
