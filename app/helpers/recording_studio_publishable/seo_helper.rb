# frozen_string_literal: true

module RecordingStudioPublishable
  module SeoHelper
    def seo_head_tags(**options)
      fields = seo_head_fields(options)
      use_slots = options.fetch(:layout_slots, true) && !options[:standalone]
      fill_seo_layout_slots(fields) if use_slots
      RecordingStudioPublishable::HeadTags.render(self, fields, layout_slots: use_slots)
    end

    private

    def seo_head_fields(options)
      titles = seo_head_titles(options)
      descriptions = seo_head_descriptions(options)
      urls = seo_head_urls(options)
      image_url, image_width, image_height = seo_head_image(options)

      titles.merge(descriptions, urls, seo_head_social(options, image_url, image_width, image_height))
    end

    def seo_head_titles(options)
      document_title = seo_head_text(options[:title])
      og_title = seo_head_text(options[:social_title]) || document_title
      { title: document_title || og_title, og_title: og_title }
    end

    def seo_head_descriptions(options)
      meta_description = seo_head_text(options[:description])
      og_description = seo_head_text(options[:social_description]) || meta_description
      { description: meta_description || og_description, og_description: og_description }
    end

    def seo_head_urls(options)
      canonical = seo_head_absolute(options[:canonical_url], options[:public_url])
      og_url = seo_head_absolute(options[:public_url], options[:canonical_url])
      { canonical_url: canonical, og_url: og_url }
    end

    def seo_head_absolute(primary, fallback)
      value = seo_head_text(primary) || seo_head_text(fallback)
      RecordingStudioPublishable::HeadTags.absolute_url(self, value)
    end

    def seo_head_text(value)
      value.to_s.strip.presence
    end

    def seo_head_robots(robots)
      return if robots == false

      seo_head_text(robots) || RecordingStudioPublishable::HeadTags::DEFAULT_ROBOTS
    end

    def seo_head_site_name
      seo_head_text(RecordingStudioPublishable.configuration.site_name)
    rescue StandardError
      nil
    end

    def seo_head_social(options, image_url, image_width, image_height)
      {
        robots: seo_head_robots(options[:robots]),
        og_type: seo_head_text(options[:og_type]) || "website",
        site_name: seo_head_text(options[:site_name]) || seo_head_site_name,
        image_url: image_url,
        image_width: image_width,
        image_height: image_height,
        json_ld: options[:json_ld]
      }
    end

    def seo_head_image(options)
      explicit = seo_head_text(options[:social_image_url])
      url = RecordingStudioPublishable::HeadTags.absolute_url(self, explicit || seo_head_default_image)
      return [nil, nil, nil] if url.blank?

      seo_head_image_size(url, explicit, options)
    end

    def seo_head_image_size(url, explicit, options)
      width = options[:social_image_width].presence
      height = options[:social_image_height].presence
      return [url, width, height] if explicit.blank?

      [
        url,
        width || RecordingStudioPublishable::HeadTags::DEFAULT_IMAGE_WIDTH,
        height || RecordingStudioPublishable::HeadTags::DEFAULT_IMAGE_HEIGHT
      ]
    end

    def seo_head_default_image
      image = RecordingStudioPublishable.configuration.default_social_image
      RecordingStudioPublishable::Defaults.resolve(image, nil)
    rescue StandardError
      nil
    end

    def fill_seo_layout_slots(fields)
      return unless respond_to?(:content_for)

      {
        document_title: fields[:title],
        seo_description: fields[:description],
        og_title: fields[:og_title],
        og_description: fields[:og_description],
        og_type: fields[:og_type],
        og_url: fields[:og_url]
      }.each { |slot, value| set_seo_layout_slot(slot, value) }
    end

    def set_seo_layout_slot(slot, value)
      return if value.blank?
      return if respond_to?(:content_for?) && content_for?(slot)

      content_for(slot, value)
    end
  end
end
