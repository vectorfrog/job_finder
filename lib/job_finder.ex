defmodule JobFinder do
  @moduledoc """
  Documentation for `JobFinder`.
  """

  @doc """
  Starts the required applications for job scraping.
  
  ## Examples

      iex> JobFinder.start()
      :ok

  """
  def start do
    {:ok, _} = Application.ensure_all_started(:venom)
    {:ok, _} = Application.ensure_all_started(:oracle)
    :ok
  end

  @doc """
  Hello world.

  ## Examples

      iex> JobFinder.hello()
      :world

  """
  def hello do
    :world
  end
end
