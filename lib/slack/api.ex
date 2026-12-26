defmodule Slack.API do
  @moduledoc """
  Slack Web API.
  """

  require Logger

  @base_url "https://slack.com/api"

  @doc """
  Req client for Slack API.
  """
  @spec client(String.t()) :: Req.Request.t()
  def client(token) do
    Req.new(base_url: @base_url, auth: {:bearer, token})
  end

  @doc """
  GET from Slack API.
  """
  @spec get(String.t(), String.t(), map() | keyword()) :: {:ok, map()} | {:error, term()}
  def get(endpoint, token, args \\ %{}) do
    result =
      Req.get(client(token),
        url: endpoint,
        params: args
      )

    case result do
      {:ok, %{body: %{"ok" => true} = body}} ->
        {:ok, body}

      {_, error} ->
        Logger.error(inspect(error))
        {:error, error}
    end
  end

  @doc """
  POST to Slack API.
  """
  @spec post(String.t(), String.t(), map() | keyword()) :: {:ok, map()} | {:error, term()}
  def post(endpoint, token, args \\ %{}) do
    result =
      Req.post(client(token),
        url: endpoint,
        form: args
      )

    case result do
      {:ok, %{body: %{"ok" => true} = body}} ->
        {:ok, body}

      {_, error} ->
        Logger.error(inspect(error))
        {:error, error}
    end
  end

  @doc """
  GET pages from Slack API as a `Stream`.

  You can start at a cursor if you pass in `:cursor` (or `:next_cursor`, kept for compatibility) as one of the
  `args`.  Note that it is assumed to be an atom key.

  Each page after the first is requested with Slack's `cursor` parameter, set to the previous page's
  `response_metadata.next_cursor`.  The stream ends at an empty cursor, or if Slack hands back the cursor it was just
  given, which would otherwise repeat the same page forever.
  """
  @spec stream(String.t(), String.t(), String.t(), map() | keyword()) :: Enumerable.t()
  def stream(endpoint, token, resource, args \\ %{}) do
    args = Map.new(args)
    {next_cursor, args} = Map.pop(args, :next_cursor)
    {cursor, args} = Map.pop(args, :cursor)

    Stream.resource(
      # start_fun
      fn -> {:start, cursor || next_cursor} end,

      # next_fun
      fn
        :done ->
          {:halt, :done}

        {_, cursor} = page ->
          case get(endpoint, token, page_args(args, cursor)) do
            {:ok, %{"ok" => true, ^resource => data} = body} ->
              {data, next_page(page, get_in(body, ["response_metadata", "next_cursor"]))}

            {_, error} ->
              raise "Error fetching #{resource}: #{inspect(error)}"
          end
      end,

      # end_fun
      fn acc ->
        acc
      end
    )
  end

  defp page_args(args, cursor) when cursor in [nil, ""], do: args
  defp page_args(args, cursor), do: Map.put(args, :cursor, cursor)

  defp next_page(_, cursor) when cursor in [nil, ""], do: :done
  defp next_page({_, cursor}, cursor) do
    Logger.warning("[Slack.API] stream got back the cursor it sent, stopping rather than refetching the same page")
    :done
  end
  defp next_page(_, cursor), do: {:page, cursor}
end
