# frozen_string_literal: true

# Dummy boots Trashable in query-only mode. These helpers load the capability
# so edge-cache tests can call recording_studio_trashable_trash!.
module TrashableFlow
  module_function

  def install!
    require "recording_studio_trashable"
    enable_on!(Article)
    enable_on!(Page)
    unless instance_variable_defined?(:@previous_allow_unconfigured_authorization)
      @previous_allow_unconfigured_authorization =
        RecordingStudioTrashable.configuration.allow_unconfigured_authorization
    end
    RecordingStudioTrashable.configuration.allow_unconfigured_authorization = true
    RecordingStudio.apply_capabilities!
    RecordingStudio::Engine.apply_model_extensions! if defined?(RecordingStudio::Engine)
  end

  def restore!
    return unless defined?(RecordingStudioTrashable)
    return unless instance_variable_defined?(:@previous_allow_unconfigured_authorization)

    RecordingStudioTrashable.configuration.allow_unconfigured_authorization =
      @previous_allow_unconfigured_authorization
    remove_instance_variable(:@previous_allow_unconfigured_authorization)
  end

  def enable_on!(model)
    return if RecordingStudio.capability_enabled?(:trashable, for: model)

    model.include RecordingStudio::Capabilities::Trashable.to
  end

  def trash!(recording, actor: nil)
    install!
    recording.recording_studio_trashable_trash!(actor: actor)
  end

  # Cache-gem adapter dispatch waits for commit, so trash purge tests turn
  # transactional fixtures off. Snapshot existing rows and delete only the
  # rows those tests commit, so later `/` renders still see seed pages first.
  def snapshot_committed_data!
    connection = ActiveRecord::Base.connection
    @committed_snapshot = {}
    (connection.tables - %w[schema_migrations ar_internal_metadata]).each do |table|
      primary_key = connection.primary_key(table)
      next if primary_key.blank?

      quoted_table = connection.quote_table_name(table)
      quoted_key = connection.quote_column_name(primary_key)
      @committed_snapshot[table] = connection.select_values("SELECT #{quoted_key} FROM #{quoted_table}")
    end
  end

  def clear_committed_data_since_snapshot!
    return unless instance_variable_defined?(:@committed_snapshot)

    connection = ActiveRecord::Base.connection
    connection.disable_referential_integrity do
      @committed_snapshot.each do |table, ids|
        delete_rows_missing_from_snapshot!(connection, table, ids)
      end
    end
    remove_instance_variable(:@committed_snapshot)
  end

  def delete_rows_missing_from_snapshot!(connection, table, ids)
    primary_key = connection.primary_key(table)
    quoted_table = connection.quote_table_name(table)
    quoted_key = connection.quote_column_name(primary_key)
    if ids.empty?
      connection.execute("DELETE FROM #{quoted_table}")
    else
      quoted_ids = ids.map { |id| connection.quote(id) }.join(", ")
      connection.execute("DELETE FROM #{quoted_table} WHERE #{quoted_key} NOT IN (#{quoted_ids})")
    end
  end
end
