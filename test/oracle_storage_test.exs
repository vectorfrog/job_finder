defmodule JobFinder.OracleStorageTest do
  use ExUnit.Case

  setup do
    {:ok, _} = Application.ensure_all_started(:oracle)
    
    # Clean up test keys after each test
    on_exit(fn ->
      # Clean up any test data
      Oracle.list_keys(:job_finder_test)
      |> Enum.each(fn key -> Oracle.delete(key) end)
    end)
    
    :ok
  end

  test "can start Oracle and store/retrieve data" do
    # Store a simple key-value with unique key
    key = {:test, "simple_key_#{System.unique_integer()}"}
    value = %{data: "test value", timestamp: DateTime.utc_now()}
    
    Oracle.put(:job_finder_test, key, value)
    
    # Retrieve the value
    retrieved = Oracle.get(:job_finder_test, key)
    
    assert retrieved == value
  end

  test "can check if key exists in Oracle" do
    key = {:test, "exists_check_#{System.unique_integer()}"}
    value = "some data"
    
    # Key shouldn't exist initially
    assert Oracle.exists?(:job_finder_test, key) == false
    
    # Store the value
    Oracle.put(:job_finder_test, key, value)
    
    # Now it should exist
    assert Oracle.exists?(:job_finder_test, key) == true
  end

  test "can delete data from Oracle" do
    key = {:test, "delete_test_#{System.unique_integer()}"}
    value = "data to delete"
    
    # Store and verify
    Oracle.put(:job_finder_test, key, value)
    assert Oracle.get(:job_finder_test, key) == value
    
    # Delete
    Oracle.delete(:job_finder_test, key)
    
    # Verify it's gone
    assert Oracle.get(:job_finder_test, key) == nil
    assert Oracle.exists?(:job_finder_test, key) == false
  end

  test "can list keys with prefix" do
    # Store multiple keys with same prefix using unique IDs
    id = System.unique_integer([:positive])
    Oracle.put(:job_finder_test, "user_#{id}_1", %{name: "Alice"})
    Oracle.put(:job_finder_test, "user_#{id}_2", %{name: "Bob"})
    Oracle.put(:other_prefix, "post_#{id}_1", %{title: "Hello"})
    
    # List keys with prefix
    test_keys = Oracle.list_keys(:job_finder_test)
    
    assert length(test_keys) >= 2
    assert {:job_finder_test, "user_1"} in test_keys or "user_1" in test_keys
    assert {:job_finder_test, "user_2"} in test_keys or "user_2" in test_keys
  end
end