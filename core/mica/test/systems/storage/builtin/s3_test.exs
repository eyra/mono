defmodule Systems.Storage.BuiltIn.S3Test do
  use ExUnit.Case, async: false
  import Mox

  alias Systems.Storage.BuiltIn.S3

  setup :verify_on_exit!

  setup do
    initial_config = Application.get_env(:mica, S3)

    Application.put_env(:mica, S3, bucket: "test-bucket", prefix: "storage", s3_backend: MockAws)

    on_exit(fn ->
      Application.put_env(:mica, S3, initial_config)
    end)

    :ok
  end

  # A ListObjectsV2 response as S3 returns it. The mock hands it to the
  # operation's own parser, so the test fails when ex_aws_s3 has no XML parser.
  @list_objects_v2_xml """
  <?xml version="1.0" encoding="UTF-8"?>
  <ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
    <Name>test-bucket</Name>
    <Prefix>storage/endpoint/</Prefix>
    <KeyCount>1</KeyCount>
    <MaxKeys>1000</MaxKeys>
    <IsTruncated>false</IsTruncated>
    <Contents>
      <Key>storage/endpoint/participant=1_source=chrome.json</Key>
      <LastModified>2026-12-16T22:52:00.000Z</LastModified>
      <ETag>"etag"</ETag>
      <Size>42</Size>
      <StorageClass>STANDARD</StorageClass>
    </Contents>
  </ListBucketResult>
  """

  describe "list_files/1" do
    test "lists the files in the folder from the S3 XML response" do
      expect(MockAws, :request!, fn %ExAws.Operation.S3{parser: parser} ->
        {:ok, response} = parser.({:ok, %{body: @list_objects_v2_xml, status_code: 200}})
        response
      end)

      assert [%{path: "participant=1_source=chrome.json", size: 42}] =
               S3.list_files("endpoint")
    end
  end
end
