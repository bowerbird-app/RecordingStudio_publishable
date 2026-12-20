# frozen_string_literal: true

module RecordingStudioPublishable
  # What a recordable returns from `publishable_saved_html` when the live
  # anonymous HTML page may be stored. `expires_in` nil keeps the copy until
  # a rebuild or a delete. A duration expires it after that time.
  class SavedHtmlPolicy
    def initialize(expires_in: nil)
      @expires_in = expires_in
    end

    attr_reader :expires_in
  end
end
