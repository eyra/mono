defmodule Mica.StoredValues do
  @moduledoc """
  Finds where the database holds a value: for a test that a value is kept in one place
  only, or in none after it is deleted.
  """

  alias Mica.Repo

  @doc "Every `table.column` of text type with a row whose value is exactly `value`."
  @spec columns_holding(String.t()) :: [String.t()]
  def columns_holding(value) when is_binary(value) do
    %{rows: rows} =
      Repo.query!("""
      SELECT table_name, column_name FROM information_schema.columns
      WHERE table_schema = current_schema()
        AND data_type IN ('text', 'character varying')
      """)

    for {table, columns} <- Enum.group_by(rows, &hd/1, &List.last/1),
        column <- columns,
        held?(table, column, value),
        do: "#{table}.#{column}"
  end

  defp held?(table, column, value) do
    %{rows: [[held?]]} =
      Repo.query!(
        ~s{SELECT EXISTS (SELECT 1 FROM "#{table}" WHERE "#{column}" = $1)},
        [value]
      )

    held?
  end
end
