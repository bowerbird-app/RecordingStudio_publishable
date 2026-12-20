# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"

require "nokogiri"
require "devise/test/integration_helpers"
require "rails/test_help"
require_relative "../support/flatpack_icon_assertions"

class QuickActionsComponentTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include FlatpackIconAssertions

  TEST_PASSWORD = "QuickActionsComponentPassword!2026"

  setup do
    @user = User.find_or_create_by!(email: "quick-actions-component@example.com") do |user|
      user.password = TEST_PASSWORD
      user.password_confirmation = TEST_PASSWORD
    end

    sign_in @user
    @root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Quick actions workspace"))
    grant_edit_access!(@root)
    @screens_in_modal = RecordingStudioPublishable.configuration.screens_in_modal
    RecordingStudioPublishable.configuration.screens_in_modal = false
  end

  teardown do
    return unless [true, false].include?(@screens_in_modal)

    RecordingStudioPublishable.configuration.screens_in_modal = @screens_in_modal
  end

  test "draft dropdown names the state and offers publish now and schedule" do
    recording = create_parent("Draft dropdown page")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: recording,
      actor: @user,
      attributes: { slug: "draft-dropdown", status: "draft" }
    ).value!

    get "/"

    assert_response :success
    section = wrapper_html(recording)
    assert_inline_trigger(section)
    assert_includes section, "Draft"
    assert_rendered_icon(section, "pencil-square")
    assert_includes section, "Publish now"
    assert_rendered_icon(section, "rocket-launch")
    assert_includes section, "Schedule"
    assert_publish_form(section, recording, size: "sm")
    refute_includes section, "Back to draft"
    refute_includes section, "Unpublish"

    schedule_link = schedule_menu_link(section)
    assert schedule_link
    assert_includes schedule_link["href"],
                    recording_studio_publishable.schedule_recording_publishable_path(recording_id: recording.id)
    refute_includes schedule_link["href"], "schedule="
    assert_nil schedule_link["data-turbo-method"]

    assert_page_link(section, recording, text: "Preview", icon: "eye", public: false)
    assert_footer_job_links(section, recording)
  end

  test "draft dropdown omits schedule when scheduling is off" do
    recording = create_parent("Draft no schedule page")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: recording,
      actor: @user,
      attributes: { slug: "draft-no-schedule", status: "draft" }
    ).value!

    RecordingStudioPublishable.configuration.stub :schedule_enabled_for, false do
      get "/"

      assert_response :success
      section = wrapper_html(recording)
      assert_includes section, "Publish now"
      assert_nil schedule_menu_link(section)
      assert_footer_job_links(section, recording)
    end
  end

  test "published dropdown names the state and offers unpublish" do
    recording = create_parent("Published dropdown page")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: recording,
      actor: @user,
      attributes: { slug: "published-dropdown", status: "published" }
    ).value!

    get "/"

    assert_response :success
    section = wrapper_html(recording)
    assert_inline_trigger(section)
    button = Nokogiri::HTML(section).at_css("button")
    icon = rendered_icon_node(button, "check-circle", variant: :solid)

    assert_includes section, "Published"
    assert_equal "default", button["data-fp-style"]
    assert_equal "0 0 24 24", icon["viewbox"]
    assert_equal "currentColor", icon["fill"]
    assert_equal "success", icon["data-icon-style"]
    assert_includes icon["class"], "fp-button-icon"
    refute_includes section, 'data-fp-style="success"'
    assert_includes section, "Unpublish"
    refute_includes section, "Back to draft"
    refute_includes section, "Publish now"
    assert schedule_menu_link(section)
    assert_page_link(section, recording, text: "View", icon: "arrow-top-right-on-square", public: true)
    assert_footer_job_links(section, recording)
  end

  test "scheduled dropdown shows the date and offers change schedule" do
    recording = create_parent("Scheduled dropdown page")
    publish_at = Time.utc(2026, 1, 22, 15, 0, 0)

    travel_to Time.utc(2026, 1, 10, 12, 0, 0) do
      RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: recording,
        actor: @user,
        attributes: {
          slug: "scheduled-dropdown",
          status: "published",
          publish_at: publish_at,
          time_zone: "UTC"
        }
      ).value!

      get "/"

      assert_response :success
      section = wrapper_html(recording)
      assert_inline_trigger(section)
      trigger_labels = Nokogiri::HTML(section).css("button span").map { |span| span.text.strip }

      assert_includes trigger_labels, "Jan 22"
      refute_includes trigger_labels, "Scheduled"
      assert_includes section, 'data-fp-style="default"'
      refute_includes section, 'data-fp-style="warning"'
      assert_includes section, "Publish now"
      assert_rendered_icon(section, "rocket-launch")
      assert_includes section, "Unpublish"
      refute_includes section, "Back to draft"
      assert_nil schedule_menu_link(section)
      assert schedule_menu_link(section, text: "Change schedule")
      assert_page_link(section, recording, text: "Preview", icon: "eye", public: false)
      refute_includes section, ">View<"
      assert_footer_job_links(section, recording)
    end
  end

  test "dropdown root is inline flex and a blank alert is not rendered" do
    recording = draft_recording("Aligned dropdown page", "aligned-dropdown")
    html = render_quick_actions(recording)
    document = Nokogiri::HTML(html)
    wrapper = document.at_css("##{RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording)}")
    classes = wrapper["class"].to_s.split

    assert_equal "publishable-quick-actions", wrapper["data-controller"]
    assert_includes classes, "inline-flex"
    assert_includes classes, "items-center"
    refute_includes classes, "contents"
    refute wrapper.at_css(".publishable-quick-actions-alert")
    refute_includes wrapper.text, "fp-alert"
    refute_includes html, "fp-toast-region"
  end

  test "dropdown uses kit trigger_label menu_class and keep-open forms" do
    recording = draft_recording("Kit hooks page", "kit-hooks")
    html = render_quick_actions(recording, menu_class: "host-publish-menu")
    document = Nokogiri::HTML(html)
    trigger = document.at_css("[data-flat-pack--button-dropdown-target='trigger']")
    menu = document.at_css("[role='menu']")
    form = document.css("form").find { |node| node.at_css("button")&.text&.include?("Publish now") }

    refute RecordingStudioPublishable::QuickActions.const_defined?(:DropdownComponent)
    assert_includes trigger["class"], "fp-button-dropdown__trigger"
    assert trigger.at_css("[data-publishable-quick-actions-target='state']")
    assert_includes menu["class"], "publishable-quick-actions-menu"
    assert_includes menu["class"], "host-publish-menu"
    assert_equal "#{RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording)}_menu", menu["id"]
    assert_equal "true", form["data-flat-pack-dropdown-keep-open"]
  end

  test "host classes attributes and state overrides merge onto the dropdown" do
    recording = draft_recording("Styled dropdown page", "styled-dropdown")

    html = render_quick_actions(
      recording,
      class: "host-publish-button",
      menu_class: "host-publish-menu",
      title: "Publish status",
      data: { publishable_host: "1" },
      states: { draft: { style: :danger, icon: "bell" } }
    )
    button = Nokogiri::HTML(html).at_css("button")
    menu = Nokogiri::HTML(html).at_css("[role='menu']")

    assert_includes button["class"], "fp-button"
    assert_includes button["class"], "inline-flex"
    assert_includes button["class"], "host-publish-button"
    assert_equal "danger", button["data-fp-style"]
    rendered_icon_node(button, "bell")
    assert_equal "Publish status", button["title"]
    assert_equal "1", button["data-publishable-host"]
    assert_includes menu["class"], "fixed"
    assert_includes menu["class"], "publishable-quick-actions-menu"
    assert_includes menu["class"], "host-publish-menu"
    assert_equal "host-publish-button", hidden_value(html, "button_class")
    assert_equal "host-publish-menu", hidden_value(html, "menu_class")
    assert hidden_value(html, "quick_actions_states").present?
  end

  test "config defaults style the dropdown and per-render values win" do
    recording = draft_recording("Config dropdown page", "config-dropdown")
    configuration = RecordingStudioPublishable.configuration
    configuration.quick_actions_button_class = "config-publish-button"
    configuration.quick_actions_menu_class = "config-publish-menu"
    configuration.quick_actions_states = { draft: { style: :warning, icon: "clock" } }

    configured = render_quick_actions(recording)
    button = Nokogiri::HTML(configured).at_css("button")
    menu = Nokogiri::HTML(configured).at_css("[role='menu']")

    assert_includes button["class"], "config-publish-button"
    assert_includes button["class"], "fp-button"
    assert_equal "warning", button["data-fp-style"]
    rendered_icon_node(button, "clock")
    assert_includes menu["class"], "config-publish-menu"

    overridden = render_quick_actions(recording, class: "host-publish-button", states: { draft: { style: :danger } })
    button = Nokogiri::HTML(overridden).at_css("button")

    assert_includes button["class"], "config-publish-button"
    assert_includes button["class"], "host-publish-button"
    assert_equal "danger", button["data-fp-style"]
    rendered_icon_node(button, "clock")
  ensure
    reset_quick_actions_style!
  end

  test "helper forwards quick action style options" do
    recording = draft_recording("Helper dropdown page", "helper-dropdown")

    html = ApplicationController.render(
      inline: "<%= render_publishable_quick_actions(@recording, class: 'from-helper', menu_class: 'helper-menu') %>",
      assigns: { recording: recording },
      layout: false
    )
    button = Nokogiri::HTML(html).at_css("button")
    menu = Nokogiri::HTML(html).at_css("[role='menu']")

    assert_includes button["class"], "from-helper"
    assert_includes button["class"], "fp-button"
    assert_includes menu["class"], "helper-menu"
  end

  test "state overrides accept icon variant and icon style" do
    recording = draft_recording("Icon style dropdown page", "icon-style-dropdown")
    configuration = RecordingStudioPublishable.configuration
    configuration.quick_actions_states = { draft: { icon_variant: :mini, icon_style: :warning } }

    configured = render_quick_actions(recording)
    icon = rendered_icon_node(Nokogiri::HTML(configured), "pencil-square", variant: :mini)

    assert_equal "secondary", Nokogiri::HTML(configured).at_css("button")["data-fp-style"]
    assert_equal "0 0 20 20", icon["viewbox"]
    assert_equal "warning", icon["data-icon-style"]

    overridden = render_quick_actions(
      recording,
      states: { draft: { icon_variant: :solid, icon_style: :danger } }
    )
    icon = rendered_icon_node(Nokogiri::HTML(overridden), "pencil-square", variant: :solid)

    assert_equal "0 0 24 24", icon["viewbox"]
    assert_equal "currentColor", icon["fill"]
    assert_equal "danger", icon["data-icon-style"]
  ensure
    reset_quick_actions_style!
  end

  test "flat list renders forms and keeps a separate id" do
    recording = draft_recording("List page", "list-page")

    html = ApplicationController.render(
      RecordingStudioPublishable::QuickActions::ListComponent.new(recording: recording, name: "menu"),
      layout: false
    )
    document = Nokogiri::HTML(html)
    wrapper_id = RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording, name: "menu")
    wrapper = document.at_css("##{wrapper_id}")

    assert wrapper
    assert_includes wrapper["class"], "publishable-quick-actions"
    assert_list_collapse(wrapper, title: "Draft", icon: "pencil-square")
    refute wrapper.at_css("[role='presentation']")
    refute wrapper.at_css("[data-controller~='flat-pack--button-dropdown']")
    assert_publish_form(wrapper.to_html, recording, renderer: "list", name: "menu")
    assert_equal "list", hidden_value(wrapper.to_html, "quick_actions_renderer")
    assert_page_link(wrapper.to_html, recording, text: "Preview", icon: "eye", public: false)
    assert_footer_job_links(wrapper.to_html, recording)
    assert_equal 1, document.css("##{wrapper_id}").length
  end

  test "published list collapse names the state and keeps the rows" do
    recording = create_parent("Published list page")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: recording,
      actor: @user,
      attributes: { slug: "published-list", status: "published" }
    ).value!

    html = ApplicationController.render(
      RecordingStudioPublishable::QuickActions::ListComponent.new(recording: recording, name: "menu"),
      layout: false
    )
    wrapper_id = RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording, name: "menu")
    wrapper = Nokogiri::HTML(html).at_css("##{wrapper_id}")

    assert_list_collapse(wrapper, title: "Published", icon: "check-circle")
    assert_includes wrapper.text, "Unpublish"
    refute_includes wrapper.text, "Publish now"
    refute wrapper.at_css("[data-controller~='flat-pack--button-dropdown']")
  end

  test "list does not keep an alert slot" do
    recording = draft_recording("List alert page", "list-alert")

    html = ApplicationController.render(
      RecordingStudioPublishable::QuickActions::ListComponent.new(
        recording: recording,
        name: "menu",
        alert: "Try again"
      ),
      layout: false
    )
    document = Nokogiri::HTML(html)
    wrapper_id = RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording, name: "menu")
    wrapper = document.at_css("##{wrapper_id}")

    assert wrapper
    refute_includes html, "publishable-quick-actions-alert"
    refute_includes html, "Try again"
    assert wrapper.at_css(".fp-menu-collapse")
  end

  test "two controls for one page get different ids" do
    recording = draft_recording("Two controls page", "two-controls")
    standalone = render_quick_actions(recording, name: "standalone")
    menu = ApplicationController.render(
      RecordingStudioPublishable::QuickActions::ListComponent.new(recording: recording, name: "menu"),
      layout: false
    )
    standalone_id = RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording, name: "standalone")
    menu_id = RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording, name: "menu")

    refute_equal standalone_id, menu_id
    assert_includes standalone, %(id="#{standalone_id}")
    assert_includes menu, %(id="#{menu_id}")
    marker = RecordingStudioPublishable::QuickActions::Presenter.recording_class(recording)
    assert_includes standalone, marker
    assert_includes menu, marker
  end

  test "reload on the control is posted with publish and the schedule screen" do
    recording = draft_recording("Reload control page", "reload-control")
    html = render_quick_actions(recording, reload: true)
    form = Nokogiri::HTML(html).css("form").find { |node| node.at_css("button")&.text&.include?("Publish now") }

    assert_equal "1", form.at_css("input[name='reload']")["value"]
    schedule = Nokogiri::HTML(html).css("a").find { |link| link.text.include?("Schedule") }
    assert_includes schedule["href"], "reload=1"
  end

  test "a list can turn reload off for one placement" do
    recording = draft_recording("Reload list page", "reload-list")
    html = ApplicationController.render(
      RecordingStudioPublishable::QuickActions::ListComponent.new(recording: recording, name: "menu", reload: false),
      layout: false
    )
    form = Nokogiri::HTML(html).css("form").find { |node| node.at_css("button")&.text&.include?("Publish now") }

    assert_equal "0", form.at_css("input[name='reload']")["value"]
  end

  test "a bad reload value raises" do
    recording = draft_recording("Bad reload page", "bad-reload")

    error = assert_raises(ArgumentError) do
      render_quick_actions(recording, reload: "yes")
    end

    assert_includes error.message, "reload"
  end

  test "a bad control name raises" do
    recording = draft_recording("Bad name page", "bad-name")

    error = assert_raises(ArgumentError) do
      render_quick_actions(recording, name: "Page nav")
    end

    assert_includes error.message, "Page nav"
  end

  test "unknown button style raises" do
    recording = draft_recording("Bad style page", "bad-style")

    error = assert_raises(ArgumentError) do
      render_quick_actions(recording, states: { draft: { style: :neon } })
    end

    assert_includes error.message, "neon"
  end

  test "collapsed menu row keeps unique ids and a working publish form" do
    recording = draft_recording("Collapsed menu page", "collapsed-menu")
    RecordingStudioPublishable.configuration.screens_in_modal = true

    html = ApplicationController.render(
      inline: <<~ERB,
        <%= render FlatPack::ButtonGroup::Component.new(variant: :outlined, collapse: :menu) do |group| %>
          <% group.button(RecordingStudioPublishable::QuickActions::Component.new(recording: @recording, name: "phone", size: :sm)) %>
        <% end %>
      ERB
      assigns: { recording: recording },
      layout: false
    )
    document = Nokogiri::HTML(html)
    ids = document.css("[id]").map { |node| node["id"] }

    assert_equal ids.uniq, ids
    quick_action_ids = ids.grep(/\Apublishable_quick_actions_/)
    assert_equal quick_action_ids.uniq, quick_action_ids
    assert quick_action_ids.length > 1

    wrapper_id = RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording, name: "phone")
    row = document.at_css(".fp-button-group-menu__row")
    panel = document.at_css(".fp-button-group-menu__panel")
    phone_list = panel.at_css(".#{RecordingStudioPublishable::QuickActions::Presenter::TARGET_PARTS.fetch(:phone_list)}")

    assert_equal 1, row.css("##{wrapper_id}").length
    refute panel.at_css("##{wrapper_id}")
    refute panel.at_css("##{wrapper_id}_menu")
    refute panel.at_css("##{wrapper_id}_state")
    assert panel.at_css(".fp-menu-collapse")
    assert phone_list
    assert_publish_form(panel.to_html, recording, size: "sm", renderer: "list", name: "phone")

    %w[schedule search social].each do |screen|
      dropdown_modal = "#{wrapper_id}-dropdown-#{screen}"
      list_modal = "#{wrapper_id}-list-#{screen}"
      assert_equal 1, document.css("##{dropdown_modal}").length
      assert_equal 0, document.css("##{list_modal}").length
      assert row.at_css("##{dropdown_modal}")
      refute panel.at_css("##{list_modal}")
      trigger = phone_list.css("button").find { |button| button["data-modal-id"] == dropdown_modal }
      assert trigger, "phone menu missing trigger for #{dropdown_modal}"
    end
    refute panel.at_css("[data-controller~='flat-pack--modal']")

    form = panel.css("form").find { |node| node.at_css("button")&.text&.include?("Publish now") }
    params = {}
    form.css("input[type='hidden']").each do |input|
      next if input["name"].blank? || input["name"] == "authenticity_token"

      params[input["name"]] = input["value"]
    end

    patch form["action"], params: params, headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert recording.reload.current_publishable.currently_published?
    phone_selector = RecordingStudioPublishable::QuickActions::Presenter.targets_selector(recording, :phone_list)
    assert_includes response.body, %(targets="#{phone_selector}")
    stream = Nokogiri::HTML(response.body).css("turbo-stream").find { |node| node["targets"] == phone_selector }
    phone_html = stream.at_css("template").inner_html
    assert_includes phone_html, %(data-modal-id="#{wrapper_id}-dropdown-search")
    refute_includes phone_html, "#{wrapper_id}-list-search"
  end

  test "screens in modal render lazy navigable modals and row triggers" do
    recording = draft_recording("Modal controls page", "modal-controls")
    RecordingStudioPublishable.configuration.screens_in_modal = true
    dropdown = Nokogiri::HTML(render_quick_actions(recording, name: "standalone"))
    list_component = RecordingStudioPublishable::QuickActions::ListComponent.new(recording: recording, name: "menu")
    list = Nokogiri::HTML(ApplicationController.render(list_component, layout: false))

    assert_modal_triggers(dropdown, recording, renderer: "dropdown", name: "standalone")
    assert_modal_triggers(list, recording, renderer: "list", name: "menu")
    assert_empty dropdown.css("a").map { |link| link.text.squish } & %w[Schedule SEO Social]
    wrapper = RecordingStudioPublishable::QuickActions::Presenter.wrapper_id(recording, name: "menu")
    %w[schedule search social].each do |screen|
      assert_equal 1, list.css("##{wrapper}-list-#{screen}").length
      refute list.at_css("##{wrapper}-dropdown-#{screen}")
    end
  end

  private

  def assert_list_collapse(wrapper, title:, icon:, variant: :outline)
    collapse = wrapper.at_css("[data-controller~='flat-pack--menu-collapse']")
    header = collapse.at_css("button.fp-menu-collapse__button")
    panel = collapse.at_css(".fp-menu-collapse__panel")
    items = collapse.at_css(".fp-menu-collapse__items")

    assert_equal "false", collapse["data-flat-pack--menu-collapse-open-value"]
    assert_equal title, header.at_css(".fp-menu-collapse__label").text
    rendered_icon_node(header.at_css(".fp-menu-collapse__icon"), icon, variant: variant)
    assert_equal "false", header["aria-expanded"]
    assert panel["hidden"]
    assert_equal "form", items.element_children.first.name
  end

  def assert_inline_trigger(section)
    state = Nokogiri::HTML(section).at_css("[data-publishable-quick-actions-target='state']")
    classes = state["class"].to_s.split

    assert_includes classes, "flex"
    assert_includes classes, "items-center"
    refute_includes classes, "inline-flex"
    refute_includes classes, "leading-none"
    assert_equal %w[svg], state.element_children.map(&:name)
    assert state.text.present?
    refute state.at_css("span")
  end

  def wrapper_html(recording)
    wrapper = RecordingStudioPublishable::QuickActions::Component.wrapper_id(recording)
    node = Nokogiri::HTML(response.body).at_css("##{wrapper}")
    node&.to_html.to_s
  end

  def schedule_menu_link(section, text: "Schedule")
    menu_link(section, text)
  end

  def menu_link(section, text)
    Nokogiri::HTML(section).css("a, button").find { |link| link.at_css("span")&.text == text }
  end

  def assert_publish_form(section, recording, size: nil, renderer: "dropdown", name: nil)
    form = Nokogiri::HTML(section).css("form").find { |node| node.at_css("button")&.text&.include?("Publish now") }
    assert form
    assert_equal "true", form["data-turbo-stream"]
    assert_equal "true", form["data-flat-pack-dropdown-keep-open"]
    assert_equal "post", form["method"]
    assert_equal "patch", form.at_css("input[name='_method']")["value"]
    assert_equal "1", form.at_css("input[name='inline']")["value"]
    assert_equal "0", form.at_css("input[name='reload']")["value"]
    assert_equal renderer, form.at_css("input[name='quick_actions_renderer']")["value"]
    assert_equal size, form.at_css("input[name='button_size']")["value"] if size
    if name
      assert_equal name, form.at_css("input[name='quick_actions_name']")["value"]
    else
      assert_nil form.at_css("input[name='quick_actions_name']")
    end
    assert_includes form["action"],
                    recording_studio_publishable.transition_recording_publishable_path(
                      recording_id: recording.id,
                      transition: "publish"
                    )
    refute_includes form["action"], "inline="
  end

  def hidden_value(section, name)
    Nokogiri::HTML(section).at_css("input[name='#{name}']")&.[]("value")
  end

  def assert_page_link(section, recording, text:, icon:, public:)
    link = menu_link(section, text)
    assert link
    assert_rendered_icon(section, icon)
    assert_equal "_blank", link["target"]
    assert_includes link["rel"].to_s, "noopener"
    assert_equal "false", link["data-turbo"]

    if public
      child = recording.publishable_child_recording
      assert child
      assert_includes link["href"], child.id.to_s
      refute_includes link["href"], "preview"
    else
      assert_includes link["href"],
                      recording_studio_publishable.preview_recording_publishable_path(recording_id: recording.id)
      refute_includes link["href"], "preview="
    end
  end

  def assert_modal_triggers(document, recording, renderer:, name:)
    presenter = RecordingStudioPublishable::QuickActions::Presenter
    wrapper = presenter.wrapper_id(recording, name: name)
    %w[schedule search social].each do |screen|
      modal_id = "#{wrapper}-#{renderer}-#{screen}"
      modal = document.at_css("##{modal_id}")
      assert modal, "missing modal #{modal_id}"
      assert_equal "flat-pack--modal flat-pack--navigable", modal["data-controller"]
      frame = modal.at_css("turbo-frame")
      assert_equal "#{modal_id}-screen", frame["id"]
      assert_equal "lazy", frame["loading"]
      assert_includes frame["src"], send("#{screen}_path_for", recording)
      trigger = document.at_css("[data-modal-id='#{modal_id}']")
      assert trigger
      assert_equal "button", trigger.name
      refute trigger["href"]
    end
    refute_includes document.to_html, 'name="publishable[publish_at]"'
    refute_includes document.to_html, 'name="publishable[slug]"'
  end

  def schedule_path_for(recording)
    recording_studio_publishable.schedule_recording_publishable_path(recording_id: recording.id)
  end

  def search_path_for(recording)
    recording_studio_publishable.search_recording_publishable_path(recording_id: recording.id)
  end

  def social_path_for(recording)
    recording_studio_publishable.social_recording_publishable_path(recording_id: recording.id)
  end

  def assert_footer_job_links(section, recording)
    refute_includes section, "Publish settings"
    assert Nokogiri::HTML(section).at_css('[role="separator"]')

    seo = menu_link(section, "SEO")
    social = menu_link(section, "Social")
    assert seo
    assert social
    assert_includes seo["href"],
                    recording_studio_publishable.search_recording_publishable_path(recording_id: recording.id)
    assert_includes social["href"],
                    recording_studio_publishable.social_recording_publishable_path(recording_id: recording.id)
    assert_nil seo["data-turbo-method"]
    assert_nil social["data-turbo-method"]
  end

  def render_quick_actions(recording, **)
    ApplicationController.render(
      RecordingStudioPublishable::QuickActions::Component.new(recording: recording, **),
      layout: false
    )
  end

  def draft_recording(title, slug)
    recording = create_parent(title)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: recording,
      actor: @user,
      attributes: { slug: slug, status: "draft" }
    ).value!
    recording
  end

  def reset_quick_actions_style!
    configuration = RecordingStudioPublishable.configuration
    configuration.quick_actions_button_class = nil
    configuration.quick_actions_menu_class = nil
    configuration.quick_actions_states = {}
  end

  def create_parent(title)
    RecordingStudio::Recording.create!(
      recordable: Page.create!(title: title),
      parent_recording: @root
    )
  end

  def grant_edit_access!(root_recording)
    result = RecordingStudioAccessible.bootstrap_owner_access!(
      recording: root_recording,
      actor: @user
    )
    result.respond_to?(:value!) ? result.value! : result
  end
end
