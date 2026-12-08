defmodule Systems.Storage.Donations do
  @moduledoc """
  Reads the participant, key, session and tool from the name of a stored
  donation (`Storage.Filename.generate/1`, e.g.
  `assignment=5_task=9_participant=p1_source=cogflex_key=run1/summary.json`),
  and groups donations per participant.

  The name is read as `generate/1` writes it: `name=value` fields joined by `_`,
  the key last. Only the key may contain `=` (`Storage.Filename.valid_identifier?/1`),
  so the key starts at the first `_key=`, and every `_` followed by `name=` before
  it starts a field. A name with a field that holds `=`, or with a field twice,
  was not written that way and has no participant or tool: a task or source can't
  pose as another participant.
  """

  @field ~r/\A([a-z]+)=([^=]*)\z/
  @field_start ~r/_(?=[a-z]+=)/
  # The ids Next gives participants: public ids, affiliate ids and "preview".
  @participant_id ~r/\A[A-Za-z0-9_-]+\z/

  def participant(path) when is_binary(path) do
    with {:ok, %{"participant" => participant}} <- fields(path),
         true <- Regex.match?(@participant_id, participant) do
      participant
    else
      _ -> nil
    end
  end

  def key(path) when is_binary(path) do
    {_identifiers, key} = split_key(path)
    key
  end

  @doc """
  One run of a tool: the part of the key before the first `/` (`<run>/summary`),
  or, in a key without `/`, before the first `-` (Feldspar's `<session>-<name>`).
  """
  def session(path) when is_binary(path) do
    case key(path) do
      nil -> nil
      key -> session_of(key)
    end
  end

  defp session_of(key) do
    separator = if String.contains?(key, "/"), do: "/", else: "-"
    key |> String.split(separator, parts: 2) |> hd()
  end

  def tool(path) when is_binary(path) do
    case fields(path) do
      {:ok, fields} -> fields["source"] || fields["task"]
      :error -> nil
    end
  end

  @doc "Files per participant, sorted on participant; files without one come last."
  def by_participant(files) when is_list(files) do
    files
    |> Enum.group_by(fn %{path: path} -> participant(path) end)
    |> Enum.sort_by(fn {participant, _} -> {is_nil(participant), participant} end)
  end

  def summaries(files) when is_list(files) do
    files
    |> by_participant()
    |> Enum.map(fn {participant, files} -> summary(participant, files) end)
  end

  defp summary(participant, files) do
    paths = Enum.map(files, fn %{path: path} -> path end)

    %{
      participant: participant,
      sessions: paths |> Enum.map(&session/1) |> Enum.uniq() |> Enum.count(),
      tools: paths |> Enum.map(&tool/1) |> Enum.reject(&is_nil/1) |> Enum.uniq() |> Enum.sort(),
      files: Enum.count(files),
      last_donation: last_donation(files)
    }
  end

  defp last_donation(files) do
    files
    |> Enum.map(fn %{timestamp: timestamp} -> timestamp end)
    |> Enum.reject(&is_nil/1)
    |> Enum.max(DateTime, fn -> nil end)
  end

  # The fields before the key, by name.
  defp fields(path) do
    case split_key(path) do
      {"", _key} -> {:ok, %{}}
      {identifiers, _key} -> identifiers |> String.split(@field_start) |> to_fields(%{})
    end
  end

  defp to_fields([], fields), do: {:ok, fields}

  defp to_fields([part | rest], fields) do
    case Regex.run(@field, part, capture: :all_but_first) do
      [name, value] when not is_map_key(fields, name) ->
        to_fields(rest, Map.put(fields, name, value))

      _ ->
        :error
    end
  end

  # The identifiers and the key, without the extension; the key is nil without one.
  defp split_key(path) do
    case String.replace_suffix(path, ".json", "") do
      "key=" <> key ->
        {"", key}

      name ->
        case String.split(name, "_key=", parts: 2) do
          [identifiers, key] -> {identifiers, key}
          [identifiers] -> {identifiers, nil}
        end
    end
  end
end
