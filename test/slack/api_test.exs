defmodule Slack.APITest do
  use ExUnit.Case, async: true
  use Mimic

  # answers like Slack: pages are picked by the `cursor` param, and anything else (`next_cursor`) is ignored
  defp slack(pages) do
    stub(Req, :get, fn _client, opts ->
      params = Map.new(opts[:params])
      send(self(), {:params, params})
      {data, next} = Map.fetch!(pages, params[:cursor])
      {:ok, %{body: %{"ok" => true, "channels" => data, "response_metadata" => %{"next_cursor" => next}}}}
    end)
  end

  test "it pages with slack's cursor param until the cursor runs out" do
    slack(%{nil => {[%{"id" => "a"}], "c2"}, "c2" => {[%{"id" => "b"}], "c3"}, "c3" => {[%{"id" => "c"}], ""}})

    ids =
      "users.conversations"
      |> Slack.API.stream("token", "channels", types: "public_channel")
      |> Enum.map(& &1["id"])

    assert ids == ~w(a b c)
    assert_received {:params, %{types: "public_channel"} = first}
    refute Map.has_key?(first, :cursor)
    refute Map.has_key?(first, :next_cursor)
    assert_received {:params, %{cursor: "c2"}}
    assert_received {:params, %{cursor: "c3"}}
  end

  test "it starts at a given cursor, under either key" do
    slack(%{"c2" => {[%{"id" => "b"}], ""}})

    assert Slack.API.stream("users.conversations", "token", "channels", next_cursor: "c2") |> Enum.to_list() == [%{"id" => "b"}]
    assert Slack.API.stream("users.conversations", "token", "channels", cursor: "c2") |> Enum.to_list() == [%{"id" => "b"}]
  end

  test "it stops if slack hands back the cursor it was given, rather than refetching that page forever" do
    slack(%{nil => {[%{"id" => "a"}], "stuck"}, "stuck" => {[%{"id" => "b"}], "stuck"}})

    assert Slack.API.stream("users.conversations", "token", "channels") |> Enum.map(& &1["id"]) == ~w(a b)
  end
end
