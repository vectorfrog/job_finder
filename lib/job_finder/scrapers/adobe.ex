defmodule JobFinder.Scrapers.Adobe do
  @moduledoc """
  Adobe careers page scraper.
  
  Handles scraping job listings from Adobe's careers site including:
  - Navigation to search results
  - Pagination detection and navigation
  - Job listing extraction
  - Individual job detail extraction
  """
  
  use Wallaby.DSL
  alias JobFinder.JobPosting

  @base_url "https://careers.adobe.com"
  @search_path "/us/en/search-results"
  
  # Default search parameters for Lehi, Utah
  @default_params %{
    qcity: "Lehi",
    qstate: "Utah",  
    qcountry: "United%20States%20of%20America"
  }

  @doc """
  Creates a browser session with Adobe-optimized settings.
  """
  def create_session do
    capabilities = %{
      chromeOptions: %{
        args: [
          "--no-sandbox",
          "--disable-dev-shm-usage",
          "--disable-extensions", 
          "--window-size=1280,800"
        ],
        binary: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
      },
      javascriptEnabled: true,
      loggingPrefs: %{browser: "OFF"}
    }
    
    Wallaby.start_session(capabilities: capabilities)
  end

  @doc """
  Builds the search URL with given parameters.
  """
  def build_search_url(params \\ @default_params) do
    query_string = params
    |> Enum.map(fn {key, value} -> "#{key}=#{value}" end)
    |> Enum.join("&")
    
    @base_url <> @search_path <> "?" <> query_string
  end

  @doc """
  Navigates to the Adobe careers search page.
  Handles JavaScript errors gracefully.
  """
  def navigate_to_search(session, params \\ @default_params) do
    url = build_search_url(params)
    
    try do
      session |> visit(url)
    catch
      # Adobe has JS errors but page still loads
      _ -> session
    end
  end

  @doc """
  Detects pagination elements and capabilities.
  Returns a map with pagination information.
  """
  def detect_pagination(session) do
    pagination_selectors = [
      ".pagination",
      ".pager", 
      "[role='navigation']",
      ".page-numbers",
      "nav[aria-label*='pagination']"
    ]
    
    pagination_info = %{found: false, next_button: nil, total_pages: 1, current_page: 1}
    
    Enum.reduce_while(pagination_selectors, pagination_info, fn selector, acc ->
      try do
        pagination_elements = session |> all(Query.css(selector, count: :any))
        if length(pagination_elements) > 0 do
          # Found pagination container, now look for next button
          next_button = find_next_button(session)
          
          # Try to count total pages
          page_count = try do
            page_elements = session |> all(Query.css("button[aria-label*='page'], a[aria-label*='page']", count: :any))
            max(length(page_elements), 1)
          rescue
            _ -> 1
          end
          
          result = %{acc | found: true, next_button: next_button, total_pages: page_count}
          {:halt, result}
        else
          {:cont, acc}
        end
      rescue
        _ -> {:cont, acc}
      end
    end)
  end

  @doc """
  Finds the next page button (could be chevron/arrow).
  Returns the button element or nil if not found.
  """
  def find_next_button(session) do
    # Based on debug output, Adobe uses 'View next page' aria-label
    next_selectors = [
      "a[aria-label='View next page']",  # Found by debug test!
      "button[aria-label='View next page']",
      "a[aria-label*='View next']",
      "button[aria-label*='next']",
      "button[aria-label*='Next']", 
      "a[aria-label*='next']",
      "a[aria-label*='Next']",
      ".pagination button:last-child",
      ".pagination a:last-child",
      "button[title*='next']",
      "button[title*='Next']",
      "[data-testid*='next']",
      "button:contains('›')",
      "button:contains('»')",
      "button:contains('→')",
      ".pagination .next",
      ".pagination [class*='next']",
      ".pagination [class*='right']",
      ".pagination [class*='forward']"
    ]
    
    Enum.reduce_while(next_selectors, nil, fn selector, _acc ->
      try do
        element = session |> find(Query.css(selector))
        {:halt, element}
      rescue
        _ -> {:cont, nil}
      end
    end)
  end

  @doc """
  Navigates to the next page using the provided next button element.
  Tries multiple click methods to ensure it works.
  """
  def navigate_to_next_page(session, next_button) do
    # First, try to scroll the button into view using JavaScript
    try do
      # Get the element's HTML to create a selector
      aria_label = Element.attr(next_button, "aria-label")
      
      if aria_label do
        # Use JavaScript to scroll and click
        js_script = """
        var element = document.querySelector('[aria-label="#{aria_label}"]');
        if (element) {
          element.scrollIntoView({behavior: 'smooth', block: 'center'});
          setTimeout(function() {
            element.click();
            console.log('Clicked via JS');
          }, 500);
          return true;
        }
        return false;
        """
        
        Wallaby.Browser.execute_script(session, js_script)
        IO.puts("   Used JavaScript click method")
      else
        # Fallback to regular click
        Element.click(next_button)
        IO.puts("   Used standard click method")
      end
    rescue
      _ ->
        # Final fallback - just try regular click
        Element.click(next_button)
        IO.puts("   Used fallback click method")
    end
    
    # Wait for page load - Adobe SPA needs time
    Process.sleep(8000)
    
    session
  end

  @doc """
  Finds all job listing elements on the current page.
  """
  def find_job_listings(session) do
    session |> all(Query.css(".jobs-list-item", count: :any))
  end

  @doc """
  Extracts job details from a single job listing element.
  Navigates to the individual job page to get full details.
  Returns a JobPosting struct.
  """
  def extract_job_details(session, job_element) do
    # Extract job URL first
    job_url = extract_job_url(job_element)
    
    # Extract basic info from listing page
    listing_title = extract_job_title(job_element)
    listing_location = extract_job_location(job_element)
    
    if job_url do
      # Navigate to the individual job page
      try do
        session = session |> visit(job_url)
        Process.sleep(2000)  # Wait for job detail page to load
        
        # Extract detailed information from job page
        job_details = extract_job_page_details(session)
        
        # Create job posting with detailed info
        JobPosting.new(%{
          id: job_url,
          title: String.trim(job_details.title || listing_title),
          company: "Adobe",
          location: String.trim(job_details.location || listing_location),
          description: job_details.description,
          url: job_url,
          source: :adobe,
          scraped_at: DateTime.utc_now(),
          metadata: %{
            job_id: job_details.job_id,
            posted_date: job_details.posted_date,
            job_type: job_details.job_type,
            experience_level: job_details.experience_level,
            full_description: job_details.full_description
          }
        })
        
      rescue
        error ->
          # If navigation fails, create job with basic info from listing
          JobPosting.new(%{
            id: job_url || generate_job_id(listing_title),
            title: String.trim(listing_title),
            company: "Adobe",
            location: String.trim(listing_location),
            url: job_url,
            source: :adobe,
            scraped_at: DateTime.utc_now(),
            metadata: %{extraction_error: inspect(error)}
          })
      end
    else
      # No URL found, create basic job posting
      JobPosting.new(%{
        id: generate_job_id(listing_title),
        title: String.trim(listing_title),
        company: "Adobe",
        location: String.trim(listing_location),
        url: "",
        source: :adobe,
        scraped_at: DateTime.utc_now(),
        metadata: %{extraction_error: "No job URL found"}
      })
    end
  end

  @doc """
  Scrapes all jobs from the current page.
  Returns a list of JobPosting structs.
  """
  def scrape_current_page(session) do
    job_elements = find_job_listings(session)
    
    Enum.map(job_elements, fn job_element ->
      extract_job_details(session, job_element)
    end)
  end

  @doc """
  Scrapes all jobs across all pages using a two-phase approach:
  Phase 1: Collect all job URLs from index pages
  Phase 2: Visit each job detail page and scrape
  Returns a list of JobPosting structs from all pages.
  """
  def scrape_all_pages(session, max_pages \\ 5) do
    IO.puts("🔍 Starting two-phase Adobe scraping...")
    
    # Phase 1: Collect all job URLs from index pages
    IO.puts("📄 Phase 1: Collecting job URLs from index pages...")
    job_urls = collect_all_job_urls(session, max_pages)
    IO.puts("✅ Found #{length(job_urls)} unique job URLs")
    
    # Phase 2: Visit each job detail page and scrape
    IO.puts("🌐 Phase 2: Scraping individual job detail pages...")
    jobs = scrape_job_details_from_urls(session, job_urls)
    IO.puts("✅ Successfully scraped #{length(jobs)} jobs")
    
    jobs
  end

  @doc """
  Phase 1: Collects all job URLs by navigating through index pages.
  Returns a list of unique job URLs.
  """
  def collect_all_job_urls(session, max_pages \\ 5) do
    # Make sure we're starting from page 1
    session = navigate_to_search(session)
    Process.sleep(2000)
    
    all_urls = []
    current_page = 1
    
    collect_urls_recursive(session, all_urls, current_page, max_pages)
  end

  @doc """
  Phase 2: Takes a list of job URLs and scrapes each job detail page.
  Returns a list of JobPosting structs.
  """
  def scrape_job_details_from_urls(session, job_urls) do
    job_urls
    |> Enum.with_index(1)
    |> Enum.map(fn {job_url, index} ->
      IO.puts("🔍 Scraping job #{index}/#{length(job_urls)}: #{Path.basename(job_url)}")
      
      # Check if job already exists in storage
      if job_exists?(job_url) do
        IO.puts("   💾 Found in storage, retrieving...")
        case get_stored_job(job_url) do
          {:ok, existing_job} -> existing_job
          {:error, _} -> scrape_individual_job(session, job_url)
        end
      else
        scrape_individual_job(session, job_url)
      end
    end)
    |> Enum.filter(& &1)  # Remove any nil results
  end

  @doc """
  Scrapes a single job by navigating directly to its URL.
  Returns a JobPosting struct or nil if scraping fails.
  """
  def scrape_individual_job(session, job_url) do
    try do
      # Navigate directly to the job detail page
      session = session |> visit(job_url)
      Process.sleep(2000)  # Wait for page to load
      
      # Extract job details from the detail page
      job_details = extract_job_page_details(session)
      
      # Create job posting
      job_posting = JobPosting.new(%{
        id: job_url,
        title: String.trim(job_details.title || "Unknown Title"),
        company: "Adobe",
        location: String.trim(job_details.location || "Unknown Location"),
        description: job_details.description,
        url: job_url,
        source: :adobe,
        scraped_at: DateTime.utc_now(),
        metadata: %{
          job_id: job_details.job_id,
          posted_date: job_details.posted_date,
          job_type: job_details.job_type,
          experience_level: job_details.experience_level,
          full_description: job_details.full_description
        }
      })
      
      # Store the job if it has a valid URL
      case store_job(job_posting) do
        {:ok, stored_job} -> 
          IO.puts("   ✅ Scraped and stored: #{stored_job.title}")
          stored_job
        {:error, _} -> 
          IO.puts("   ⚠️ Scraped but storage failed: #{job_posting.title}")
          job_posting
      end
      
    rescue
      error ->
        IO.puts("   ❌ Failed to scrape #{job_url}: #{inspect(error)}")
        nil
    end
  end

  @doc """
  Extracts detailed job information from an individual job posting page.
  Returns a map with comprehensive job details.
  """
  def extract_job_page_details(session) do
    try do
      # Wait for job detail page to fully load
      Process.sleep(1000)
      
      # Extract job title
      title = try do
        session |> find(Query.css("h1")) |> Element.text() |> String.trim()
      rescue
        _ ->
          try do
            session |> find(Query.css(".job-title, [data-testid*='title'], h2")) |> Element.text() |> String.trim()
          rescue
            _ -> nil
          end
      end
      
      # Extract job ID
      job_id = try do
        # Look for job ID in various places
        page_text = session |> text()
        cond do
          String.contains?(page_text, "Job ID") ->
            Regex.run(~r/Job ID[:\s]+(\w+)/i, page_text) |> List.last()
          String.contains?(page_text, "Req ID") ->
            Regex.run(~r/Req ID[:\s]+(\w+)/i, page_text) |> List.last()
          String.contains?(page_text, "Reference") ->
            Regex.run(~r/Reference[:\s]+(\w+)/i, page_text) |> List.last()
          true -> nil
        end
      rescue
        _ -> nil
      end
      
      # Extract location
      location = try do
        # Try multiple selectors for location
        selectors = [
          ".job-location", 
          "[data-testid*='location']",
          ".location",
          "span:contains('Utah')",
          "span:contains('Lehi')",
          "div:contains('Location')"
        ]
        
        Enum.reduce_while(selectors, nil, fn selector, _acc ->
          try do
            element = session |> find(Query.css(selector))
            text = Element.text(element) |> String.trim()
            if String.length(text) > 0 do
              {:halt, text}
            else
              {:cont, nil}
            end
          rescue
            _ -> {:cont, nil}
          end
        end)
      rescue
        _ -> nil
      end
      
      # Extract full job description
      description = try do
        # Try to find job description section
        desc_selectors = [
          ".job-description",
          "[data-testid*='description']",
          ".description", 
          ".job-content",
          "div:contains('What you'll do')",
          "div:contains('Job Description')",
          ".job-details"
        ]
        
        Enum.reduce_while(desc_selectors, nil, fn selector, _acc ->
          try do
            element = session |> find(Query.css(selector))
            text = Element.text(element) |> String.trim()
            if String.length(text) > 50 do  # Ensure it's substantial content
              {:halt, text}
            else
              {:cont, nil}
            end
          rescue
            _ -> {:cont, nil}
          end
        end)
      rescue
        _ -> nil
      end
      
      # Extract posted date
      posted_date = try do
        page_text = session |> text()
        cond do
          String.contains?(page_text, "Posted") ->
            Regex.run(~r/Posted[:\s]+([^,\n]+)/i, page_text) |> List.last() |> String.trim()
          String.contains?(page_text, "Date posted") ->
            Regex.run(~r/Date posted[:\s]+([^,\n]+)/i, page_text) |> List.last() |> String.trim()
          true -> nil
        end
      rescue
        _ -> nil
      end
      
      # Extract job type
      job_type = try do
        page_text = session |> text()
        cond do
          String.contains?(page_text, "Full-time") -> "Full-time"
          String.contains?(page_text, "Part-time") -> "Part-time" 
          String.contains?(page_text, "Contract") -> "Contract"
          String.contains?(page_text, "Intern") -> "Internship"
          true -> nil
        end
      rescue
        _ -> nil
      end
      
      # Extract experience level
      experience_level = try do
        page_text = session |> text()
        cond do
          String.contains?(page_text, "Senior") -> "Senior"
          String.contains?(page_text, "Lead") -> "Lead"
          String.contains?(page_text, "Principal") -> "Principal"
          String.contains?(page_text, "Junior") -> "Junior"
          String.contains?(page_text, "Entry") -> "Entry Level"
          true -> nil
        end
      rescue
        _ -> nil
      end
      
      # Get all page text as fallback
      full_description = try do
        session |> text() |> String.trim()
      rescue
        _ -> ""
      end
      
      %{
        title: title,
        job_id: job_id,
        location: location,
        description: description,
        posted_date: posted_date,
        job_type: job_type,
        experience_level: experience_level,
        full_description: full_description
      }
      
    rescue
      error ->
        %{
          title: nil,
          job_id: nil,
          location: nil,
          description: nil,
          posted_date: nil,
          job_type: nil,
          experience_level: nil,
          full_description: "",
          extraction_error: inspect(error)
        }
    end
  end

  @doc """
  Checks if a job posting already exists in Oracle by URL.
  Returns true if the job exists, false otherwise.
  """
  def job_exists?(job_url) when is_binary(job_url) do
    result = Oracle.get(:job_finder, {:adobe_job, job_url})
    case result do
      nil -> false
      _job_data -> true
    end
  end

  @doc """
  Stores a job posting in Oracle using the URL as the primary key.
  Returns {:ok, job_posting} on success, {:error, reason} on failure.
  """
  def store_job(job_posting = %JobPosting{}) do
    storage_key = {:adobe_job, job_posting.url}
    job_data = JobPosting.to_map(job_posting)
    
    result = Oracle.put(:job_finder, storage_key, job_data)
    case result do
      :ok -> 
        {:ok, job_posting}
      error -> 
        {:error, error}
    end
  end

  @doc """
  Retrieves a stored job posting by URL.
  Returns {:ok, job_posting} if found, {:error, :not_found} if not found.
  """
  def get_stored_job(job_url) when is_binary(job_url) do
    result = Oracle.get(:job_finder, {:adobe_job, job_url})
    case result do
      nil ->
        {:error, :not_found}
      job_data ->
        # Convert the stored map back to a JobPosting struct
        job_posting = struct(JobPosting, job_data)
        {:ok, job_posting}
    end
  end

  @doc """
  Enhanced extract_job_details that checks for existing jobs before scraping detail pages.
  Only navigates to job detail page if the job doesn't already exist in Oracle.
  """
  def extract_job_details_with_storage(session, job_element) do
    # Extract job URL first
    job_url = extract_job_url(job_element)
    
    # Extract basic info from listing page
    listing_title = extract_job_title(job_element)
    listing_location = extract_job_location(job_element)
    
    if job_url && job_exists?(job_url) do
      # Job already exists, retrieve from storage
      case get_stored_job(job_url) do
        {:ok, existing_job} ->
          existing_job
        {:error, _} ->
          # Fallback to creating basic job posting if retrieval fails
          create_basic_job_posting(job_url, listing_title, listing_location, "Storage retrieval failed")
      end
    else
      # Job doesn't exist, scrape and store it
      job_posting = extract_job_details(session, job_element)
      
      # Store the job posting if it has a valid URL
      if job_posting.url != "" do
        case store_job(job_posting) do
          {:ok, stored_job} -> stored_job
          {:error, _} -> job_posting  # Return job even if storage fails
        end
      else
        job_posting
      end
    end
  end

  @doc """
  Scrapes all jobs from the current page with storage optimization.
  Uses extract_job_details_with_storage to avoid re-scraping existing jobs.
  """
  def scrape_current_page_with_storage(session) do
    job_elements = find_job_listings(session)
    
    Enum.map(job_elements, fn job_element ->
      extract_job_details_with_storage(session, job_element)
    end)
  end

  # Private helper functions

  defp extract_job_title(job_element) do
    try do
      job_element |> find(Query.css("h3")) |> Element.text()
    rescue
      _ -> 
        try do
          job_element |> find(Query.css("a")) |> Element.text()
        rescue
          _ -> 
            # Fallback: get first line of text
            Element.text(job_element) 
            |> String.split("\n") 
            |> List.first() 
            |> String.trim()
        end
    end
  end

  defp extract_job_url(job_element) do
    try do
      link = job_element |> find(Query.css("a"))
      href = Element.attr(link, "href")
      # Convert relative URL to absolute if needed
      if String.starts_with?(href, "/") do
        @base_url <> href
      else
        href
      end
    rescue
      _ -> nil
    end
  end

  defp extract_job_location(job_element) do
    try do
      job_element |> find(Query.css("span")) |> Element.text()
    rescue
      _ -> 
        # Extract from full text as fallback
        full_text = Element.text(job_element)
        lines = String.split(full_text, "\n") |> Enum.map(&String.trim/1)
        Enum.find(lines, "Remote", fn line -> 
          String.contains?(line, ["UT", "Utah", "Remote", "Lehi", "CA", "NY"])
        end)
    end
  end

  defp generate_job_id(url_or_title) do
    :crypto.hash(:md5, url_or_title) 
    |> Base.encode16(case: :lower)
  end

  defp create_basic_job_posting(job_url, title, location, error_message) do
    JobPosting.new(%{
      id: job_url || generate_job_id(title),
      title: String.trim(title),
      company: "Adobe",
      location: String.trim(location),
      url: job_url || "",
      source: :adobe,
      scraped_at: DateTime.utc_now(),
      metadata: %{extraction_error: error_message}
    })
  end

  defp collect_urls_recursive(_session, all_urls, current_page, max_pages) when current_page > max_pages do
    Enum.uniq(all_urls)
  end

  defp collect_urls_recursive(session, all_urls, current_page, max_pages) do
    IO.puts("📄 Collecting URLs from page #{current_page}...")
    
    # Get job URLs from current page (fast - no detail page visits)
    page_urls = collect_job_urls_from_current_page(session)
    updated_urls = all_urls ++ page_urls
    
    IO.puts("   Found #{length(page_urls)} URLs on page #{current_page}")
    IO.puts("   Total URLs so far: #{length(updated_urls)}")
    
    # Show first URL of this page for debugging
    if length(page_urls) > 0 do
      IO.puts("   First URL on page: #{List.first(page_urls) |> Path.basename()}")
    end
    
    # Check if we should continue
    if current_page < max_pages do
      # Wait a bit before looking for next button
      Process.sleep(2000)
      
      # Find the next button
      next_button = find_next_button(session)
      
      if next_button do
        IO.puts("   Found next button, clicking...")
        
        # Store first job URL before click to detect changes
        first_job_before = List.first(page_urls)
        
        # Navigate using the improved method
        navigate_to_next_page(session, next_button)
        IO.puts("   Waiting for new content to load...")
        
        # Check if content changed by looking at first job
        new_page_urls = collect_job_urls_from_current_page(session)
        first_job_after = List.first(new_page_urls)
        
        if first_job_before == first_job_after and length(new_page_urls) > 0 do
          IO.puts("   ⚠️  Content didn't change, checking if button is still clickable...")
          
          # Sometimes need to wait longer for AJAX
          Process.sleep(5000)
          
          # Check one more time
          final_urls = collect_job_urls_from_current_page(session)
          if List.first(final_urls) == first_job_before do
            IO.puts("   ❌ Pagination failed - same content. May have reached the end.")
            Enum.uniq(updated_urls)
          else
            IO.puts("   ✅ Content loaded after extended wait")
            collect_urls_recursive(session, updated_urls, current_page + 1, max_pages)
          end
        else
          IO.puts("   ✅ Successfully navigated to page #{current_page + 1}")
          collect_urls_recursive(session, updated_urls, current_page + 1, max_pages)
        end
      else
        IO.puts("✅ No next button found - reached last page")
        Enum.uniq(updated_urls)
      end
    else
      IO.puts("✅ Reached max pages limit (#{max_pages})")
      Enum.uniq(updated_urls)
    end
  end

  @doc """
  Collects job URLs from the current index page without visiting detail pages.
  Returns a list of job URLs.
  """
  def collect_job_urls_from_current_page(session) do
    job_elements = find_job_listings(session)
    
    Enum.map(job_elements, fn job_element ->
      extract_job_url(job_element)
    end)
    |> Enum.filter(& &1)  # Remove nil URLs
  end

end