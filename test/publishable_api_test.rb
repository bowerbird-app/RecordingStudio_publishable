# frozen_string_literal: true

require "test_helper"

class PublishableApiTest < Minitest::Test
  SUMMARIES = RecordingStudioPublishable::Api::ACTIONS.transform_values { |spec| spec.fetch(:summary) }.freeze
  DESCRIPTIONS = RecordingStudioPublishable::Api::ACTIONS.transform_values { |spec| spec.fetch(:description) }.freeze
  SUCCESS_DESCRIPTIONS = {
    publish: "Recording published.",
    unpublish: "Recording unpublished.",
    update_publishable: "Publishable updated."
  }.freeze

  def test_registration_is_nil_when_recording_studio_api_is_undefined
    refute Object.const_defined?(:RecordingStudioApi, false)

    assert_nil RecordingStudioPublishable::Api.register_capability_action!
  end

  def test_registration_is_nil_without_the_input_contract
    api = Module.new
    serializers = Module.new
    serializers.const_set(:RecordingSerializer, Class.new)
    api.const_set(:Serializers, serializers)
    api.define_singleton_method(:capability_action) { |*| nil }
    api.define_singleton_method(:register_capability_action) { |*| raise "registered an action" }
    Object.const_set(:RecordingStudioApi, api)

    assert_nil RecordingStudioPublishable::Api.register_capability_action!
  ensure
    remove_recording_studio_api!
  end

  def test_registration_registers_the_three_publishable_actions
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!

      assert_equal(%i[publish unpublish update_publishable], api.registrations.map { |row| row.fetch(:name) })
      assert_registered_action(api, :publish, :post)
      assert_registered_action(api, :unpublish, :post)
      assert_registered_action(api, :update_publishable, :patch)
      api.registrations.each { |row| assert_equal "public", row.fetch(:api) }
    end
  end

  def test_success_schema_is_an_object_with_snapshot_properties
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      expected = {
        type: "object",
        properties: RecordingStudioPublishable::Api::PublishableSnapshot.schema_properties
      }

      %i[publish unpublish update_publishable].each do |name|
        schema = registration(api, name).dig(:openapi, :responses, "200", :content, "application/json", :schema)

        assert_equal expected, schema
      end
    end
  end

  def test_second_registration_does_not_add_another_row
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      RecordingStudioPublishable::Api.register_capability_action!

      assert_equal 3, api.registrations.size
    end
  end

  def test_registration_registers_each_named_api
    with_fake_recording_studio_api(api_names: %w[public operations partners]) do |api|
      RecordingStudioPublishable::Api.register_capability_action!

      assert_equal(
        %w[public operations partners].product(%i[publish unpublish update_publishable]),
        registered_pairs(api)
      )
    end
  end

  def test_existing_action_on_one_api_does_not_block_other_apis
    existing = { ["public", :publish] => Object.new }
    with_fake_recording_studio_api(api_names: %w[public operations partners], existing_actions: existing) do |api|
      RecordingStudioPublishable::Api.register_capability_action!

      assert_equal(
        [
          ["public", :unpublish],
          ["public", :update_publishable],
          ["operations", :publish],
          ["operations", :unpublish],
          ["operations", :update_publishable],
          ["partners", :publish],
          ["partners", :unpublish],
          ["partners", :update_publishable]
        ],
        registered_pairs(api)
      )
    end
  end

  def test_contract_strips_route_keys_and_rejects_an_unknown_key
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      contract = registration(api, :update_publishable).fetch(:input_contract)
      stripped = contract.call(
        "slug" => "launch",
        "api_key" => "public",
        api_version: "v1",
        member_action: { "slug" => "launch" }
      )
      unknown = contract.call(slug: "launch", api_key: "public", "api_version" => "v1", extra: true)

      assert_operator contract.class, :<, RecordingStudioApi::ActionInputContract
      assert_equal({ slug: "launch" }, stripped.value)
      assert_equal ["Unknown parameters: extra"], unknown.errors
    end
  end

  def test_publish_contract_rejects_status
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      publish_contract = registration(api, :publish).fetch(:input_contract)
      result = publish_contract.call(status: "published")

      assert_same publish_contract, registration(api, :unpublish).fetch(:input_contract)
      assert_equal ["Unknown parameters: status"], result.errors
    end
  end

  def test_update_contract_accepts_slug_and_scheduled_status
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      contract = registration(api, :update_publishable).fetch(:input_contract)
      accepted = contract.call(slug: "launch", status: "scheduled", api_key: "public", "api_version" => "v1")
      blank = contract.call(status: "")
      unknown = contract.call(slug: "launch", extra: "no")

      assert_equal [], accepted.errors
      assert_equal({ slug: "launch", status: "scheduled" }, accepted.value)
      assert_equal ["status must be one of: draft, published, scheduled"], blank.errors
      assert_equal ["Unknown parameters: extra"], unknown.errors
    end
  end

  def test_invalid_input_raises_the_api_error_when_that_class_exists
    with_fake_recording_studio_api do
      error = assert_raises(RecordingStudioApi::InvalidActionInputError) do
        RecordingStudioPublishable::Api.invalid_input!("Social image is invalid", details: ["Social image is invalid"])
      end

      assert_equal "Social image is invalid", error.message
      assert_equal ["Social image is invalid"], error.details
    end
  end

  def test_invalid_input_raises_standard_error_without_the_api_error_class
    error = assert_raises(StandardError) do
      RecordingStudioPublishable::Api.invalid_input!("Social image is invalid", details: ["Social image is invalid"])
    end

    assert_instance_of StandardError, error
    assert_equal "Social image is invalid", error.message
  end

  def test_engine_registers_api_actions_before_the_api_initializer
    initializer = RecordingStudioPublishable::Engine.initializers.find do |candidate|
      candidate.name == "recording_studio_publishable.register_recording_studio_api_action"
    end

    assert_equal "recording_studio_api.after_initialize", initializer.before
  end

  def test_override_openapi_changes_one_type_and_leaves_generic_copy
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      RecordingStudioPublishable::Api.override_openapi(
        type: "Article",
        action: :publish,
        title: "Article - Publish",
        description: "Publishes this article now."
      )

      article = RecordingStudioPublishable::Api.openapi_for(action: :publish, type: "Article")
      page = RecordingStudioPublishable::Api.openapi_for(action: :publish, type: "Page")
      registered = registration(api, :publish).fetch(:openapi)

      assert_equal "Article - Publish", article.fetch(:title)
      assert_equal "Publishes this article now.", article.fetch(:description)
      refute article.key?(:tag_suffix)
      assert_equal DESCRIPTIONS.fetch(:publish), page.fetch(:description)
      refute page.key?(:title)
      refute page.key?(:tag_suffix)
      assert_equal DESCRIPTIONS.fetch(:publish), registered.fetch(:description)
      refute registered.key?(:title)
      refute registered.key?(:tag_suffix)
      assert_equal SUMMARIES.fetch(:publish), registered.fetch(:summary)
    end
  ensure
    RecordingStudioPublishable::Api.override_openapi(type: "Article", action: :publish)
  end

  def test_override_openapi_stores_tag_suffix_for_that_type_and_action
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      RecordingStudioPublishable::Api.override_openapi(
        type: "Article",
        action: :publish,
        tag_suffix: "Settings"
      )

      article_publish = RecordingStudioPublishable::Api.openapi_for(action: :publish, type: "Article")
      article_unpublish = RecordingStudioPublishable::Api.openapi_for(action: :unpublish, type: "Article")
      page = RecordingStudioPublishable::Api.openapi_for(action: :publish, type: "Page")
      generic = RecordingStudioPublishable::Api.openapi_for(action: :publish)
      lookup = registration(api, :publish).fetch(:openapi_for)
      looked_up = lookup.call(type: "Article", action: :publish)

      assert_equal "Settings", article_publish.fetch(:tag_suffix)
      assert_equal DESCRIPTIONS.fetch(:publish), article_publish.fetch(:description)
      assert_equal SUMMARIES.fetch(:publish), article_publish.fetch(:summary)
      refute article_publish.key?(:title)
      assert_equal "Settings", looked_up.fetch(:tag_suffix)
      refute article_unpublish.key?(:tag_suffix)
      refute page.key?(:tag_suffix)
      refute generic.key?(:tag_suffix)
      refute registration(api, :publish).fetch(:openapi).key?(:tag_suffix)
    end
  ensure
    RecordingStudioPublishable::Api.override_openapi(type: "Article", action: :publish)
  end

  def test_action_copy_names_this_recording_without_access_roles
    forbidden = [/Access/i, /:edit/, /\bAdmin\b/, /\brole\b/i]

    RecordingStudioPublishable::Api::ACTIONS.each do |name, spec|
      blob = [spec.fetch(:summary), spec.fetch(:description)].join(" ")
      assert_includes spec.fetch(:summary), "this recording"
      assert_includes spec.fetch(:description), "this recording"
      refute_includes blob, "Press Kit"
      forbidden.each { |pattern| refute_match pattern, blob }
      assert_equal spec.fetch(:summary), SUMMARIES.fetch(name)
      assert_equal spec.fetch(:description), DESCRIPTIONS.fetch(name)
    end

    %i[publish unpublish update_publishable].each do |name|
      description = RecordingStudioPublishable::Api::ACTIONS.fetch(name).fetch(:description)
      assert_includes description, "public_path"
      assert_includes description, "public_url"
      assert_includes description, "default_url_options"
      assert_includes description, "just_published"
    end

    RecordingStudioPublishable::Api::PublishableSnapshot::FIELDS.each_value do |field|
      description = field.fetch(:description)
      forbidden.each { |pattern| refute_match pattern, description }
      refute_includes description, "press kit"
      refute_includes description, "Press Kit"
    end
  end

  def test_update_contract_carries_approved_field_wording
    with_fake_recording_studio_api do |api|
      RecordingStudioPublishable::Api.register_capability_action!
      fields = registration(api, :update_publishable).fetch(:input_contract).fields

      assert_equal(
        RecordingStudioPublishable::Api::PublishableSnapshot::FIELDS.dig(:status, :description),
        fields.dig(:status, :description)
      )
      assert_equal(
        RecordingStudioPublishable::Api::PublishableSnapshot::FIELDS.dig(
          :social_image_attachment_recording_id, :description
        ),
        fields.dig(:social_image_attachment_recording_id, :description)
      )
      refute fields.key?(:public_path)
      refute fields.key?(:public_url)
    end
  end

  private

  def assert_registered_action(api, name, verb)
    row = registration(api, name)
    openapi = row.fetch(:openapi)
    schema = openapi.dig(:responses, "200", :content, "application/json", :schema)
    properties = schema.fetch(:properties)

    assert_equal :publishable, row.fetch(:capability)
    assert_equal "1.0.0", row.fetch(:version)
    assert_equal verb, row.fetch(:http_verb)
    assert_equal :member, row.fetch(:scope)
    assert_equal :edit, row.fetch(:required_role)
    assert_equal [DESCRIPTIONS.fetch(name)], row.fetch(:version_notes)
    assert_respond_to row.fetch(:openapi_for), :call
    assert_instance_of RecordingStudioPublishable::Api::Perform::Bound, row.fetch(:handler)
    assert_equal name, row.fetch(:handler).action_name
    assert_equal RecordingStudioPublishable::Api::PublishableSnapshot, row.fetch(:serializer)
    refute openapi.key?(:tags)
    assert_equal SUMMARIES.fetch(name), openapi.fetch(:summary)
    assert_equal DESCRIPTIONS.fetch(name), openapi.fetch(:description)
    assert_equal SUCCESS_DESCRIPTIONS.fetch(name), openapi.dig(:responses, "200", :description)
    assert_includes openapi.dig(:responses, "403", :description), "API access does not have the edit role."
    assert_includes openapi.dig(:responses, "403", :description), "publish gate"
    assert_equal "Publishable input is invalid.", openapi.dig(:responses, "422", :description)
    refute schema.key?(:$ref)
    RecordingStudioPublishable::Api::PublishableSnapshot.schema_properties.each_key do |key|
      assert properties.key?(key), "OpenAPI 200 schema is missing #{key}"
    end
    assert_equal "string", properties.dig(:id, :type)
    assert_equal "date-time", properties.dig(:created_at, :format)
    assert_equal true, properties.dig(:parent_id, :nullable)
    assert_equal({ type: "string" }, properties.fetch(:publishable_recording_id))
    assert_equal "string", properties.dig(:public_path, :type)
    assert_equal true, properties.dig(:public_path, :nullable)
    assert_includes properties.dig(:public_path, :description), "nested snapshot id"
    assert_equal "string", properties.dig(:public_url, :type)
    assert_equal true, properties.dig(:public_url, :nullable)
    assert_includes properties.dig(:public_url, :description), "default_url_options"
    assert_equal "boolean", properties.dig(:just_published, :type)
    assert_equal %w[draft published scheduled], properties.dig(:status, :enum)
    assert_equal(
      RecordingStudioPublishable::Api::PublishableSnapshot::FIELDS.dig(:status, :description),
      properties.dig(:status, :description)
    )
  end

  def registration(api, name)
    api.registrations.find { |row| row.fetch(:name) == name }
  end

  def registered_pairs(api)
    api.registrations.map { |row| [row.fetch(:api), row.fetch(:name)] }
  end

  def with_fake_recording_studio_api(api_names: %w[public], existing_actions: {})
    api = Module.new
    serializers = Module.new
    serializers.const_set(:RecordingSerializer, Class.new)
    api.const_set(:Serializers, serializers)
    api.const_set(:ActionInputContract, fake_action_input_contract_class)
    api.const_set(:UnsupportedActionError, Class.new(StandardError))
    api.const_set(:InvalidActionInputError, invalid_action_input_error_class)
    registrations = []
    install_named_api(api, registrations, existing_actions, api_names)
    api.define_singleton_method(:registrations) { registrations }
    Object.const_set(:RecordingStudioApi, api)
    yield api
  ensure
    remove_recording_studio_api!
  end

  def install_named_api(api, registrations, existing_actions, api_names)
    normalized = existing_actions.each_with_object({}) do |(key, value), output|
      api_name, action_name = key
      output[[api_name.to_s, action_name]] = value
    end
    configuration = fake_api_configuration(api_names)
    api.define_singleton_method(:configuration) { configuration }
    api.define_singleton_method(:capability_action) do |name, api: :public|
      key = [api.to_s, name]
      normalized[key] || registrations.find { |row| row[:api] == api.to_s && row[:name] == name }
    end
    api.define_singleton_method(:register_capability_action) do |name, api: :public, **options|
      registrations << options.merge(name: name, api: api.to_s)
    end
  end

  def fake_api_configuration(api_names)
    definitions = api_names.map { |name| Struct.new(:name).new(name.to_s) }
    Struct.new(:definitions) do
      def each_api(&)
        definitions.each(&)
      end
    end.new(definitions)
  end

  def fake_action_input_contract_class
    result_class = Struct.new(:success?, :value, :errors, keyword_init: true)
    evaluator = method(:evaluate_contract)
    Class.new do
      define_method(:initialize) do |definition|
        normalized = definition.to_h.deep_symbolize_keys
        @fields = normalized.fetch(:fields)
        @reject_unknown = normalized.fetch(:reject_unknown, true)
      end
      attr_reader :fields

      define_method(:call) do |raw_params|
        evaluator.call(@fields, @reject_unknown, raw_params, result_class)
      end
    end
  end

  def evaluate_contract(fields, reject_unknown, raw_params, result_class)
    params = raw_params.to_h.deep_symbolize_keys
    errors = []
    unknown_keys = params.keys - fields.keys
    errors << "Unknown parameters: #{unknown_keys.sort.join(', ')}" if reject_unknown && unknown_keys.any?
    output = {}
    fields.each { |field_name, rules| append_field_value(params, field_name, rules, output, errors) }
    result_class.new(success?: errors.empty?, value: errors.empty? ? output : nil, errors: errors)
  end

  def append_field_value(params, field_name, rules, output, errors)
    return unless params.key?(field_name)

    value = rules[:type].to_sym == :string ? params[field_name].to_s : params[field_name]
    if rules[:enum] && !Array(rules[:enum]).include?(value)
      errors << "#{field_name} must be one of: #{Array(rules[:enum]).join(', ')}"
      return
    end
    if rules.fetch(:allow_blank, true) == false && value.blank?
      errors << "#{field_name} cannot be blank"
      return
    end

    output[field_name] = value
  end

  def invalid_action_input_error_class
    Class.new(StandardError) do
      attr_reader :details

      def initialize(message = nil, details: [])
        super(message)
        @details = details
      end
    end
  end

  def remove_recording_studio_api!
    Object.send(:remove_const, :RecordingStudioApi) if Object.const_defined?(:RecordingStudioApi, false)
  end
end
