admin_user = User.find_or_create_by!(email: "admin@admin.com") do |u|
  u.password = "Password"
  u.password_confirmation = "Password"
end

viewer_user = User.find_or_create_by!(email: "viewer@admin.com") do |u|
  u.password = "Password"
  u.password_confirmation = "Password"
end

free_user = User.find_or_create_by!(email: "free@admin.com") do |u|
  u.password = "Password"
  u.password_confirmation = "Password"
end

workspace = Workspace.find_or_create_by!(name: "Studio Workspace")
folder = Folder.find_or_create_by!(name: "Product Docs")
page = Page.find_or_create_by!(title: "Launch Checklist")
hidden_page = Page.find_or_create_by!(title: "Staff-only notes")
draft_page = Page.find_or_create_by!(title: "Coming soon")
scheduled_page = Page.find_or_create_by!(title: "Winter preview")
article = Article.find_or_create_by!(title: "Spring Release Notes") do |record|
  record.excerpt = "A second publishable recordable type routed through ArticlesController#show."
end

root_recording = RecordingStudio.create_root_recording!(workspace, actor: admin_user)

folder_recording = root_recording.recording_for(folder)
folder_recording ||= root_recording.record(folder, actor: admin_user, parent_recording: root_recording)

page_recording = root_recording.recording_for(page)
page_recording ||= root_recording.record(page, actor: admin_user, parent_recording: folder_recording)

hidden_page_recording = root_recording.recording_for(hidden_page)
hidden_page_recording ||= root_recording.record(hidden_page, actor: admin_user, parent_recording: folder_recording)

draft_page_recording = root_recording.recording_for(draft_page)
draft_page_recording ||= root_recording.record(draft_page, actor: admin_user, parent_recording: folder_recording)

scheduled_page_recording = root_recording.recording_for(scheduled_page)
scheduled_page_recording ||= root_recording.record(scheduled_page, actor: admin_user, parent_recording: folder_recording)

article_recording = root_recording.recording_for(article)
article_recording ||= root_recording.record(article, actor: admin_user, parent_recording: folder_recording)

Current.actor = RecordingStudio::ActorResolver.resolve_actor.call(admin_user)
Current.impersonator = nil

if defined?(RecordingStudioAccessible)
  RecordingStudioAccessible.bootstrap_owner_access!(recording: root_recording, actor: admin_user)
  RecordingStudioAccessible.grant_access(
    recording: root_recording,
    actor: viewer_user,
    role: :view,
    manager_actor: admin_user
  )
  RecordingStudioAccessible.grant_access(
    recording: root_recording,
    actor: free_user,
    role: :edit,
    manager_actor: admin_user
  )
end

publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
  parent_recording: page_recording,
  actor: admin_user,
  attributes: {
    slug: "launch-checklist",
    status: "published",
    seo_title: "Launch Checklist",
    seo_description: "A demo page published through the RecordingStudioPublishable addon.",
    social_title: "Launch Checklist",
    social_description: "Dummy app publishable state",
    meta_robots: "index,follow"
  }
).value!

hidden_publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
  parent_recording: hidden_page_recording,
  actor: admin_user,
  attributes: {
    slug: "staff-only-notes",
    status: "published",
    social_title: "Staff-only notes",
    social_description: "Live, but hidden from search.",
    meta_robots: "noindex,follow"
  }
).value!

RecordingStudioPublishable::Services::Publishables::Update.call(
  parent_recording: draft_page_recording,
  actor: admin_user,
  attributes: {
    slug: "coming-soon",
    status: "draft"
  }
)

RecordingStudioPublishable::Services::Publishables::Update.call(
  parent_recording: scheduled_page_recording,
  actor: admin_user,
  attributes: {
    slug: "winter-preview",
    status: "published",
    publish_at: 2.weeks.from_now,
    seo_title: "Winter preview",
    seo_description: "A demo page scheduled for later.",
    social_title: "Winter preview",
    social_description: "Dummy app scheduled publishable state"
  }
)

article_publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
  parent_recording: article_recording,
  actor: admin_user,
  attributes: {
    slug: "spring-release-notes",
    status: "published",
    seo_title: "Spring Release Notes",
    seo_description: "A demo article published through the ArticlesController mapping.",
    social_title: "Spring Release Notes",
    social_description: "Dummy app article publishable state",
    meta_robots: "index,follow"
  }
).value!

puts "Seeded: admin@admin.com / Password"
puts "Seeded: viewer@admin.com / Password"
puts "Seeded: free@admin.com / Password (can edit, cannot publish in development)"
puts "Seeded: Workspace '#{workspace.name}' with root recording ##{root_recording.id}"
puts "Seeded: Page '#{page.title}' with publishable child ##{publishable_recording.id}"
puts "Seeded: Page '#{hidden_page.title}' published with noindex"
puts "Seeded: Page '#{draft_page.title}' as unpublished draft"
puts "Seeded: Page '#{scheduled_page.title}' scheduled for later"
puts "Seeded: Article '#{article.title}' with publishable child ##{article_publishable_recording.id}"
