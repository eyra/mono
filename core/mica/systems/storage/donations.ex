defmodule Systems.Storage.Donations do
  @moduledoc """
  Reads the participant, key, session and tool from the name of a stored
  donation (`Storage.Filename.generate/1`, e.g.
  `assignment=5_task=9_participant=p1_source=cogflex_key=run1/summary.json`),
  and groups donations per participant.

  A name is `name=value` fields joined by `_`, the key last. The donate API
  writes `task` before `participant`, the crew page `participant` before `task`.
  New names hold `=` only in the key (`Storage.Filename.valid_identifier?/1`);
  older names may hold it in a task or source, and names written before release
  #29 keep empty fields (`source=`, `participant=`).

  The participant is read only from a name with exactly one `participant=` (at
  the start or after `_`) before its last `_key=`. Since release #32.1 the server
  writes the participant of every crew member, before the key, so a task or
  source that names another participant makes two there, and the name has none;
  what the key holds after its last `_key=` can't. An older name with `=` in its
  task or source and a single `participant=` keeps its participant. A name
  cannot show the rest: before release #32.1 the participant came from the
  client (the donate API's context, the crew page's panel info), so those names
  carry the id the client reported, and a crew page name of then without a
  participant could get one from its task.

  The tool is the source, else the task, from a name that splits into fields:
  every `_` followed by `name=` before the first `_key=` starts one, no field may
  hold `=` or come twice, and an empty field counts as absent.
  """

  @field ~r/\A([a-z]+)=([^=]*)\z/
  @field_start ~r/_(?=[a-z]+=)/
  @participant_marker ~r/(?:\A|_)participant=/
  # The ids Next gives participants (public ids, affiliate ids, panel subs and "preview"),
  # up to the next field or the end. A sub may be `.` or `..`, which is no folder to put
  # files in (`Storage.Controller`), so those are refused.
  @participant ~r/(?:\A|_)participant=(?!\.{1,2}(?:_[a-z]+=|\z))([A-Za-z0-9._-]+?)(?=_[a-z]+=|\z)/

  def participant(path) when is_binary(path) do
    name = path |> String.replace_suffix(".json", "") |> before_last_key()

    with [_one] <- Regex.scan(@participant_marker, name),
         [participant] <- Regex.run(@participant, name, capture: :all_but_first) do
      participant
    else
      _ -> nil
    end
  end

  # A name that starts with its key has no other fields.
  defp before_last_key("key=" <> _key), do: ""

  defp before_last_key(name) do
    case :binary.matches(name, "_key=") do
      [] -> name
      matches -> binary_part(name, 0, matches |> List.last() |> elem(0))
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
        to_fields(rest, Map.put(fields, name, if(value == "", do: nil, else: value)))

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
