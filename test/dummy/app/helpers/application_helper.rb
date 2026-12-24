module ApplicationHelper
  include DummyLayoutHelper
  include RecordingStudioPublishable::ApplicationHelper

  def dummy_page_nav(title:, subtitle: nil, back_url: nil, back_label: "Home", close_url: nil, close_label: "Close")
    content_for(:title, title)
    content_for(:subtitle, subtitle) if subtitle.present?

    nav = {
      round: true,
      style: :default,
      back_href: back_url,
      back_tooltip: back_label
    }
    if close_url.present?
      nav[:anchor_href] = close_url
      nav[:anchor_tooltip] = close_label
    end
    flat_pack_page_nav(**nav)
  end

  # Workspace switcher and Sign out. Recording Studio's default layout already
  # draws page buttons, so this chrome stays separate from that group.
  def dummy_host_chrome
    return unless user_signed_in?
    return if publishable_hides_page_nav_right?

    chrome = []
    switcher = recording_studio_root_switch_for(style: :ghost, size: :sm)
    chrome << switcher if switcher
    chrome << FlatPack::Button::Component.new(
      text: "Sign out",
      style: :ghost,
      size: :sm,
      href: main_app.destroy_user_session_path,
      data: { turbo_method: :delete }
    )
    return if chrome.empty?

    render(FlatPack::ButtonGroup::Component.new(variant: :outlined, collapse: :menu, collapse_at: 1200)) do |group|
      chrome.each { |component| group.button(component) }
    end
  end

  # Workspace, sign out, and page actions share one collapsing group.
  # The language field stays beside Back so it is rendered once.
  def dummy_host_actions
    styles = {
      primary: { style: :ghost, size: :sm },
      secondary: { style: :ghost, size: :sm },
      destructive: { style: :ghost, size: :sm }
    }
    if publishable_hides_page_nav_right? || !user_signed_in?
      return page_nav_button_group(styles: styles, variant: :outlined, collapse: :menu)
    end

    chrome = []
    switcher = recording_studio_root_switch_for(style: :ghost, size: :sm)
    chrome << switcher if switcher
    chrome << FlatPack::Button::Component.new(
      text: "Sign out",
      style: :ghost,
      size: :sm,
      href: main_app.destroy_user_session_path,
      data: { turbo_method: :delete }
    )

    items = page_nav_items
    return if chrome.empty? && items.empty?

    render(FlatPack::ButtonGroup::Component.new(variant: :outlined, collapse: :menu, collapse_at: 1200)) do |group|
      chrome.each { |component| group.button(component) }
      items.each do |item|
        child = if item.component?
          item.component
        else
          FlatPack::PageNavRoleStyles.button_for(item, styles: styles)
        end
        group.button(child, overflow: item.overflow)
      end
    end
  end
end
