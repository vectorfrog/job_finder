defmodule JobFinder.JobPosting do
  @moduledoc """
  Represents a job posting scraped from a job board.
  
  This struct contains all the essential information about a job posting,
  including metadata for tracking and deduplication.
  """

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          company: String.t(),
          location: String.t() | nil,
          description: String.t() | nil,
          url: String.t(),
          source: atom(),
          posted_date: Date.t() | nil,
          scraped_at: DateTime.t(),
          keywords: [String.t()],
          metadata: map()
        }

  defstruct [
    :id,
    :title,
    :company,
    :location,
    :description,
    :url,
    :source,
    :posted_date,
    :scraped_at,
    :keywords,
    :metadata
  ]

  @doc """
  Creates a new JobPosting with required fields and defaults.
  """
  def new(attrs) do
    %__MODULE__{
      id: Map.fetch!(attrs, :id),
      title: Map.fetch!(attrs, :title),
      company: Map.fetch!(attrs, :company),
      url: Map.fetch!(attrs, :url),
      source: Map.fetch!(attrs, :source),
      location: Map.get(attrs, :location),
      description: Map.get(attrs, :description),
      posted_date: Map.get(attrs, :posted_date),
      scraped_at: Map.get(attrs, :scraped_at, DateTime.utc_now()),
      keywords: Map.get(attrs, :keywords, []),
      metadata: Map.get(attrs, :metadata, %{})
    }
  end

  @doc """
  Generates a unique storage key for Oracle based on source and job ID.
  """
  def storage_key(%__MODULE__{source: source, id: id}) do
    {:job_posting, source, id}
  end

  @doc """
  Validates that a JobPosting has all required fields.
  """
  def valid?(%__MODULE__{} = job) do
    required_fields = [:id, :title, :company, :url, :source]
    
    Enum.all?(required_fields, fn field ->
      value = Map.get(job, field)
      not is_nil(value) and value != ""
    end)
  end

  @doc """
  Extracts keywords from job title and description.
  """
  def extract_keywords(%__MODULE__{title: title, description: description} = job) do
    text = "#{title} #{description || ""}"
    
    keywords = 
      text
      |> String.downcase()
      |> String.split(~r/\W+/, trim: true)
      |> Enum.filter(&(String.length(&1) > 2))
      |> Enum.uniq()
      |> Enum.take(20)  # Limit to prevent bloat
    
    %{job | keywords: keywords}
  end

  @doc """
  Checks if the job posting matches any of the given search keywords.
  """
  def matches_keywords?(%__MODULE__{} = job, search_keywords) when is_list(search_keywords) do
    job_text = "#{job.title} #{job.description || ""}" |> String.downcase()
    
    Enum.any?(search_keywords, fn keyword ->
      keyword_lower = String.downcase(keyword)
      String.contains?(job_text, keyword_lower)
    end)
  end

  @doc """
  Converts JobPosting to a map suitable for JSON serialization.
  """
  def to_map(%__MODULE__{} = job) do
    Map.from_struct(job)
    |> Map.update(:posted_date, nil, &date_to_string/1)
    |> Map.update(:scraped_at, nil, &DateTime.to_iso8601/1)
  end

  defp date_to_string(nil), do: nil
  defp date_to_string(%Date{} = date), do: Date.to_iso8601(date)
  defp date_to_string(date), do: date
end