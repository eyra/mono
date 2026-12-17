defmodule Mica.StoredValues do
  @moduledoc """
  Finds where the database holds a value: for a test that a value is kept in one place
  only, or in none after it is deleted.
  """

  alias Mica.Repo

  @strings ~w(text varchar citext)
  @string_arrays ~w(_text _varchar _citext)
  @json ~w(json jsonb)

  @doc """
  Every `table.column` with a row that holds `value`: a string column equal to it, a string
  array with it as an element, or JSON with it as a string anywhere inside.
  """
  @spec columns_holding(String.t()) :: [String.t()]
  def columns_holding(value) when is_binary(value) do
    %{rows: rows} =
      Repo.query!("""
      SELECT table_name, column_name, udt_name FROM information_schema.columns
      WHERE table_schema = current_schema()
      """)

    for [table, column, type] <- rows,
        condition = condition(column, type),
        condition != nil,
        held?(table, condition, value),
        do: "#{table}.#{column}"
  end

  @doc "The tables with a column that holds `value` (`columns_holding/1`)."
  @spec tables_holding(String.t()) :: [String.t()]
  def tables_holding(value) do
    value
    |> columns_holding()
    |> Enum.map(&(&1 |> String.split(".") |> hd()))
    |> Enum.uniq()
  end

  defp condition(column, type) when type in @strings, do: ~s{"#{column}" = $1}
  defp condition(column, type) when type in @string_arrays, do: ~s{$1 = ANY("#{column}")}

  defp condition(column, type) when type in @json,
    do: ~s{strpos("#{column}"::text, to_json($1::text)::text) > 0}

  defp condition(_column, _type), do: nil

  defp held?(table, condition, value) do
    %{rows: [[held?]]} =
      Repo.query!(~s{SELECT EXISTS (SELECT 1 FROM "#{table}" WHERE #{condition})}, [value])

    held?
  end
end
