# frozen_string_literal: true

if defined?(RecordingStudioApi)
  RecordingStudioApi.configure do |config|
    config.rate_limit_api_pre_auth_enabled = false
    config.rate_limit_api_enabled = false
    config.rate_limit_oauth_enabled = false
    config.root_type = "Workspace"
    config.admin_root_recordable_type_names = []
  end
end
