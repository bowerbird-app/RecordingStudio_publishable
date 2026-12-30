# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in recording_studio_publishable.gemspec
gemspec

# recording_studio is not published to RubyGems; resolve the gemspec pin from GitHub.
gem "recording_studio", "~> 7.16", github: "bowerbird-app/RecordingStudio", tag: "v7.16.2"

gem "devise"
gem "flat_pack", ">= 0.5.19", github: "bowerbird-app/flatpack", tag: "v0.5.19"
gem "pg", "~> 1.1"
gem "puma"
gem "sprockets-rails"
# Engine tests boot the dummy from this bundle. The dummy Gemfile already has
# turbo-rails. The modal save stream uses its tag builder.
gem "turbo-rails"
gem "view_component", "~> 4.19"

gem "recording_studio_accessible", "~> 0.58", github: "bowerbird-app/RecordingStudio_accessible", tag: "v0.58.0"
gem "recording_studio_api", "~> 1.21", github: "bowerbird-app/RecordingStudio_api", tag: "v1.21.2",
                                       require: false
gem "recording_studio_attachable", "~> 0.34", github: "bowerbird-app/RecordingStudio_attachable", tag: "v0.34.0"
gem "recording_studio_cache", "~> 0.10", github: "bowerbird-app/RecordingStudio_cache", tag: "v0.10.0"
# API depends on these. They are not published to RubyGems.
gem "recording_studio_icons", "~> 0.5", github: "bowerbird-app/RecordingStudio_icons", tag: "v0.5.0",
                                        require: false
gem "recording_studio_logs", "~> 0.9", github: "bowerbird-app/RecordingStudio_logs", tag: "v0.9.0",
                                       require: false
gem "recording_studio_metrics", "~> 0.10", github: "bowerbird-app/RecordingStudio_metrics",
                                           tag: "v0.10.0", require: false
gem "recording_studio_moveable", "~> 6.1", github: "bowerbird-app/RecordingStudio_moveable", tag: "v6.1.0",
                                           require: false
gem "recording_studio_root_switchable", "~> 0.17",
    github: "bowerbird-app/RecordingStudio_root_switchable", tag: "v0.17.0"
# Engine tests boot the dummy from this bundle. Locale cookie bypass renders
# html lang from Internationalization, the same gem the dummy Gemfile pins.
gem "recording_studio_internationalization",
    github: "bowerbird-app/RecordingStudio_Internationalization", tag: "v0.3.1"
gem "recording_studio_trashable", "~> 1.3", github: "bowerbird-app/RecordingStudio_trashable",
                                            tag: "v1.3.0", require: false

group :development, :test do
  gem "debug"
  gem "minitest-mock"
  gem "simplecov", require: false
end

group :development do
  gem "rubocop", require: false
  gem "rubocop-rails", require: false
end
