# frozen_string_literal: true

module DummyLayoutHelper
  def dummy_language_selector
    return if respond_to?(:publishable_hides_page_nav_right?) && publishable_hides_page_nav_right?
    return unless respond_to?(:recording_studio_language_selector)

    locales = RecordingStudioInternationalization.configuration.available_locales
    return if locales.count < 2

    # No stacked label. The bar is one row, and the select already shows the language.
    form_with(
      url: recording_studio_internationalization.locale_path,
      method: :patch,
      class: "dummy-language-selector inline-flex items-center",
      data: { turbo: false, controller: "flat-pack--auto-submit" }
    ) do |form|
      safe_join([
        form.hidden_field(:return_to, value: request.fullpath),
        render(FlatPack::Select::Component.new(
          name: "locale",
          label: nil,
          options: locales.map { |locale| [locale.name, locale.code.to_s] },
          value: I18n.locale.to_s,
          placeholder: nil,
          aria: { label: t("recording_studio.internationalization.selector.label") },
          data: { action: "change->flat-pack--auto-submit#submitNow" }
        ))
      ])
    end
  end

  def dummy_locale_attributes
    return { lang: I18n.locale.to_s } unless respond_to?(:recording_studio_locale_attributes)

    recording_studio_locale_attributes
  end

  def dummy_document_attributes
    attributes = { "data-theme" => "rounded", lang: I18n.locale.to_s }
    attributes.merge!(recording_studio_locale_attributes) if respond_to?(:recording_studio_locale_attributes)
    return attributes unless respond_to?(:flat_pack_copy_data)

    attributes[:data] = (attributes[:data] || {}).merge(flat_pack_copy_data)
    attributes
  end
end
