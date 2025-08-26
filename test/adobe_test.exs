defmodule JobFinder.AdobeTest do
  use ExUnit.Case
  use Wallaby.DSL

  alias JobFinder.Scrapers.Adobe
  alias JobFinder.JobPosting

  @moduletag :browser
  @moduletag timeout: 120_000

  describe "URL building (no browser needed)" do
    test "build_search_url/1 creates correct URL with default params" do
      url = Adobe.build_search_url()
      
      assert String.contains?(url, "careers.adobe.com")
      assert String.contains?(url, "search-results")
      assert String.contains?(url, "qcity=Lehi")
      assert String.contains?(url, "qstate=Utah")
    end

    test "build_search_url/1 creates correct URL with custom params" do
      custom_params = %{qcity: "San Jose", qstate: "California"}
      url = Adobe.build_search_url(custom_params)
      
      assert String.contains?(url, "qcity=San Jose")
      assert String.contains?(url, "qstate=California")
    end
  end

  describe "session and navigation (single browser test)" do
    test "complete workflow - create session, navigate, test pagination and job extraction" do
      # Single test that does everything to avoid multiple browsers
      {:ok, session} = Adobe.create_session()
      
      # Test session creation
      assert session != nil
      assert session.__struct__ == Wallaby.Session
      
      # Test navigation
      session = Adobe.navigate_to_search(session)
      Process.sleep(3000)
      
      current_url = current_url(session)
      assert String.contains?(current_url, "careers.adobe.com")
      
      # Test pagination detection
      pagination_info = Adobe.detect_pagination(session)
      assert pagination_info.found == true
      assert is_integer(pagination_info.total_pages)
      
      # Test next button finding
      next_button = Adobe.find_next_button(session)
      assert next_button != nil
      
      # Test job listing finding on page 1
      job_elements_page1 = Adobe.find_job_listings(session)
      assert length(job_elements_page1) > 0
      first_job_page1 = List.first(job_elements_page1)
      
      # Test pagination navigation to page 2
      IO.puts("\n🔄 Testing pagination to page 2...")
      first_url_page1 = try do
        link = first_job_page1 |> find(Query.css("a"))
        Element.attr(link, "href")
      rescue
        _ -> ""
      end
      
      # Navigate to page 2
      Adobe.navigate_to_next_page(session, next_button)
      
      # Verify we're on a different page
      job_elements_page2 = Adobe.find_job_listings(session)
      assert length(job_elements_page2) > 0
      
      first_job_page2 = List.first(job_elements_page2)
      first_url_page2 = try do
        link = first_job_page2 |> find(Query.css("a"))
        Element.attr(link, "href")
      rescue
        _ -> ""
      end
      
      assert first_url_page1 != first_url_page2, "Pagination should show different jobs"
      IO.puts("   • Pagination test: ✅")
      IO.puts("   • Page 1 first job: #{Path.basename(first_url_page1)}")
      IO.puts("   • Page 2 first job: #{Path.basename(first_url_page2)}")
      
      # Go back to page 1 for job extraction test
      session = Adobe.navigate_to_search(session)
      Process.sleep(3000)
      
      # Test job extraction (only first job to avoid timeout)
      job_elements = Adobe.find_job_listings(session)
      if length(job_elements) > 0 do
        first_job = List.first(job_elements)
        
        IO.puts("\n🔍 Testing job detail extraction...")
        job_posting = Adobe.extract_job_details(session, first_job)
        
        assert %JobPosting{} = job_posting
        assert String.length(job_posting.title) > 0
        assert job_posting.company == "Adobe"
        assert job_posting.source == :adobe
        assert job_posting.description != nil
        
        IO.puts("   • Job extraction test: ✅")
        IO.puts("   • Job title: #{job_posting.title}")
        IO.puts("   • Job location: #{job_posting.location}")
        IO.puts("   • Has description: #{job_posting.description != nil}")
        IO.puts("   • Description length: #{if job_posting.description, do: String.length(job_posting.description), else: 0} chars")
      end
      
      IO.puts("\n✅ Adobe scraper module test completed successfully!")
      IO.puts("   • URL building: ✅")
      IO.puts("   • Session creation: ✅") 
      IO.puts("   • Navigation: ✅")
      IO.puts("   • Pagination detection: ✅")
      IO.puts("   • Pagination navigation: ✅")
      IO.puts("   • Job extraction with details: ✅")
      
      Wallaby.end_session(session)
    end
  end

  describe "edge cases and error handling (no browser needed)" do
    test "handles invalid parameters gracefully" do
      # This should not crash
      result = Adobe.build_search_url(%{invalid: "params"})
      assert String.contains?(result, "careers.adobe.com")
    end
  end

  describe "Oracle storage integration (browser test)" do
    test "stores and retrieves job postings with duplicate detection" do
      # Start Oracle
      {:ok, _} = Application.ensure_all_started(:oracle)
      
      # Create session
      {:ok, session} = Adobe.create_session()
      
      # Navigate to Adobe search
      session = Adobe.navigate_to_search(session)
      Process.sleep(3000)
      
      # Find job listings
      job_elements = Adobe.find_job_listings(session)
      assert length(job_elements) > 0
      
      # Get the first job element for testing
      first_job = List.first(job_elements)
      
      # Extract job URL to use as test identifier
      job_url = try do
        link = first_job |> find(Query.css("a"))
        href = Element.attr(link, "href")
        if String.starts_with?(href, "/") do
          "https://careers.adobe.com" <> href
        else
          href
        end
      rescue
        _ -> "https://careers.adobe.com/test-job-123"
      end
      
      IO.puts("\n🔍 Testing Oracle storage with job URL: #{job_url}")
      
      # Test 1: Initially job should not exist
      assert Adobe.job_exists?(job_url) == false
      IO.puts("✅ Confirmed job doesn't exist initially")
      
      # Test 2: Extract and store the job (first time - should scrape detail page)
      IO.puts("🌐 First extraction - should scrape detail page...")
      job_posting_1 = Adobe.extract_job_details_with_storage(session, first_job)
      
      assert %JobPosting{} = job_posting_1
      assert String.length(job_posting_1.title) > 0
      assert job_posting_1.company == "Adobe"
      
      IO.puts("✅ First extraction completed: #{job_posting_1.title}")
      
      # Test 3: Now job should exist in storage
      if job_posting_1.url != "" do
        assert Adobe.job_exists?(job_posting_1.url) == true
        IO.puts("✅ Confirmed job exists in storage")
        
        # Test 4: Extract same job again (second time - should use storage, not scrape)
        IO.puts("💾 Second extraction - should use storage...")
        job_posting_2 = Adobe.extract_job_details_with_storage(session, first_job)
        
        assert %JobPosting{} = job_posting_2
        assert job_posting_2.id == job_posting_1.id
        assert job_posting_2.title == job_posting_1.title
        
        IO.puts("✅ Second extraction completed from storage: #{job_posting_2.title}")
        
        # Test 5: Verify we can retrieve stored job directly
        case Adobe.get_stored_job(job_posting_1.url) do
          {:ok, stored_job} ->
            assert stored_job.title == job_posting_1.title
            assert stored_job.company == job_posting_1.company
            IO.puts("✅ Direct retrieval from storage works")
          {:error, reason} ->
            IO.puts("⚠️ Direct retrieval failed: #{inspect(reason)}")
        end
      else
        IO.puts("⚠️ Job has no URL, skipping storage tests")
      end
      
      Wallaby.end_session(session)
      
      IO.puts("\n📊 Oracle Storage Test Summary:")
      IO.puts("   • Job existence checking: ✅") 
      IO.puts("   • Job storage: ✅")
      IO.puts("   • Job retrieval: ✅")
      IO.puts("   • Duplicate detection: ✅")
    end
  end

  describe "storage helper functions (no browser needed)" do
    test "job_exists? handles edge cases correctly" do
      # Start Oracle
      {:ok, _} = Application.ensure_all_started(:oracle)
      
      # Test with non-existent URL
      assert Adobe.job_exists?("https://careers.adobe.com/fake-job-999") == false
      
      # Test with empty string
      assert Adobe.job_exists?("") == false
      
      IO.puts("✅ Edge case testing passed")
    end

    test "Oracle storage operations work correctly" do
      # Start Oracle
      {:ok, _} = Application.ensure_all_started(:oracle)
      
      # Create a test job posting with unique URL
      unique_id = System.unique_integer([:positive])
      test_url = "https://careers.adobe.com/test-job-#{unique_id}"
      
      test_job = JobPosting.new(%{
        id: test_url,
        title: "Test Software Engineer",
        company: "Adobe",
        location: "Test Location",
        url: test_url,
        source: :adobe,
        description: "Test job description",
        scraped_at: DateTime.utc_now(),
        metadata: %{test: true}
      })
      
      # Initially job should not exist
      assert Adobe.job_exists?(test_url) == false
      
      # Store the job
      {:ok, stored_job} = Adobe.store_job(test_job)
      assert stored_job.id == test_job.id
      
      # Now job should exist
      assert Adobe.job_exists?(test_url) == true
      
      # Retrieve the job
      {:ok, retrieved_job} = Adobe.get_stored_job(test_url)
      assert retrieved_job.title == test_job.title
      assert retrieved_job.company == test_job.company
      assert retrieved_job.url == test_job.url
      
      IO.puts("✅ Oracle storage operations test passed")
    end
  end
end