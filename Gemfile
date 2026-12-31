# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in recording_studio_publishable.gemspec
gemspec

# recording_studio is not published to RubyGems; resolve the gemspec pin from GitHub.
gem "recording_studio", "~> 7.17", github: "bowerbird-app/RecordingStudio", tag: "v7.17.0"

gem "devise"
gem "flat_pack", "~> 0.5", github: "bowerbird-app/flatpack", tag: "v0.5.42"
gem "pg", "~> 1.1"
gem "puma"
gem "sprockets-rails"
# Engine tests boot the dummy from this bundle. The dummy Gemfile already has
# turbo-rails. The modal save stream uses its tag builder.
gem "turbo-rails"
gem "view_component", "~> 4.19"

gem "recording_studio_accessible", "~> 0.71", github: "bowerbird-app/RecordingStudio_accessible", tag: "v0.71.0"
gem "recording_studio_api", "~> 1.34", github: "bowerbird-app/RecordingStudio_api", tag: "v1.34.0",
                                       require: false
gem "recording_studio_attachable", "~> 0.49", github: "bowerbird-app/RecordingStudio_attachable", tag: "v0.49.2"
gem "recording_studio_cache", "~> 0.11", github: "bowerbird-app/RecordingStudio_cache", tag: "v0.11.0"
# API depends on these. They are not published to RubyGems.
gem "recording_studio_icons", "~> 0.6", github: "bowerbird-app/RecordingStudio_icons", tag: "v0.6.0",
                                        require: false
gem "recording_studio_logs", "~> 0.10", github: "bowerbird-app/RecordingStudio_logs", tag: "v0.10.0",
                                        require: false
gem "recording_studio_metrics", "~> 0.12", github: "bowerbird-app/RecordingStudio_metrics",
                                           tag: "v0.12.0", require: false
gem "recording_studio_moveable", "~> 6.2", github: "bowerbird-app/RecordingStudio_moveable", tag: "v6.2.0",
                                           require: false
gem "recording_studio_root_switchable", "~> 0.23",
    github: "bowerbird-app/RecordingStudio_root_switchable", tag: "v0.23.0"
# Engine tests boot the dummy from this bundle. Locale cookie bypass renders
# html lang from Internationalization, the same gem the dummy Gemfile pins.
gem "recording_studio_internationalization", "~> 0.4",
    github: "bowerbird-app/RecordingStudio_Internationalization", tag: "v0.4.0"
gem "recording_studio_trashable", "~> 1.4", github: "bowerbird-app/RecordingStudio_trashable",
                                            tag: "v1.4.0", require: false

group :development, :test do
  gem "debug"
  gem "minitest-mock"
  gem "simplecov", require: false
end

group :development do
  gem "rubocop", require: false
  gem "rubocop-rails", require: false
end
