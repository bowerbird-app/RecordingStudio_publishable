# frozen_string_literal: true

require "erb"
require "json"

module RecordingStudioPublishable
  class HeadTags
    LAYOUT_OWNED = %i[description og_type og_site_name og_title og_description og_url].freeze
    DEFAULT_IMAGE_WIDTH = 1200
    DEFAULT_IMAGE_HEIGHT = 630
    DEFAULT_ROBOTS = "index,follow"

    class << self
      def render(view, fields, layout_slots: false)
        skip = layout_slots ? LAYOUT_OWNED : []
        rows = tags_for(view, fields, skip)
        json_ld = json_ld_tag(fields[:json_ld])
        rows << json_ld if json_ld
        view.safe_join(rows, "\n")
      end

      def absolute_url(view, path)
        return path if path.blank?

        string = path.to_s
        return string if string.match?(%r{\Ahttps?://}i)
        return string unless base_url?(view)

        "#{view.request.base_url}#{string}"
      end

      def json_ld_payload(json_ld)
        case json_ld
        when nil, ""
          nil
        when String
          json_ld.strip.presence
        when Hash, Array
          json_ld.to_json
        end
      end

      private

      def tags_for(view, fields, skip)
        (seo_tags(view, fields, skip) + social_tags(view, fields, skip)).compact
      end

      def seo_tags(view, fields, skip)
        [
          meta_name(view, skip, :description, "description", fields[:description]),
          canonical_tag(view, fields[:canonical_url]),
          meta_name(view, [], :robots, "robots", fields[:robots])
        ]
      end

      def social_tags(view, fields, skip)
        open_graph_tags(view, fields, skip) + twitter_tags(view, fields)
      end

      def open_graph_tags(view, fields, skip)
        [
          meta_property(view, skip, :og_type, "og:type", fields[:og_type]),
          meta_property(view, skip, :og_site_name, "og:site_name", fields[:site_name]),
          meta_property(view, skip, :og_title, "og:title", fields[:og_title]),
          meta_property(view, skip, :og_description, "og:description", fields[:og_description]),
          meta_property(view, skip, :og_url, "og:url", fields[:og_url]),
          meta_property(view, [], :og_image, "og:image", fields[:image_url]),
          meta_property(view, [], :og_image_width, "og:image:width", image_dimension(fields, :image_width)),
          meta_property(view, [], :og_image_height, "og:image:height", image_dimension(fields, :image_height))
        ]
      end

      def twitter_tags(view, fields)
        [
          twitter_card(view, fields[:image_url]),
          meta_name(view, [], :twitter_title, "twitter:title", fields[:og_title]),
          meta_name(view, [], :twitter_description, "twitter:description", fields[:og_description]),
          meta_name(view, [], :twitter_image, "twitter:image", fields[:image_url])
        ]
      end

      def image_dimension(fields, key)
        fields[:image_url].present? ? fields[key] : nil
      end

      def meta_name(view, skip, key, name, content)
        return if skip.include?(key) || content.blank?

        view.tag.meta(name: name, content: content)
      end

      def meta_property(view, skip, key, property, content)
        return if skip.include?(key) || content.blank?

        view.tag.meta(property: property, content: content)
      end

      def canonical_tag(view, href)
        return if href.blank?

        view.tag.link(rel: "canonical", href: href)
      end

      def twitter_card(view, image_url)
        card = image_url.present? ? "summary_large_image" : "summary"
        view.tag.meta(name: "twitter:card", content: card)
      end

      def json_ld_tag(json_ld)
        payload = json_ld_payload(json_ld)
        return if payload.blank?

        escaped = ERB::Util.json_escape(payload)
        %(<script type="application/ld+json">#{escaped}</script>).html_safe
      end

      def base_url?(view)
        view.respond_to?(:request) && view.request.respond_to?(:base_url) && view.request.base_url.present?
      end
    end
  end
end
