using Azure.Storage.Blobs;
using Intellishelf.Domain.Files.Services;
using Intellishelf.Integration.Tests.Infra.Fixtures;
using Xunit;

namespace Intellishelf.Integration.Tests;

[Collection("Integration Tests")]
public sealed class FileStorageServiceTests(AzuriteFixture azuriteFixture)
{
    private const string UserId = "user";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task GivenNoContainer_WhenFileUploaded_ThenOnlyFileIsReadableWithoutCredentials(bool deleteUserFilesFirst)
    {
        // Arrange
        var containerClient = new BlobContainerClient(
            azuriteFixture.ConnectionString,
            $"covers-{Guid.NewGuid():N}",
            new BlobClientOptions(BlobClientOptions.ServiceVersion.V2025_11_05));
        var service = new FileStorageService(containerClient);
        byte[] content = [1, 2, 3];
        using var anonymousClient = new HttpClient();

        // Act
        if (deleteUserFilesFirst)
            Assert.True((await service.DeleteAllUserFilesAsync(UserId)).IsSuccess);

        var result = await service.UploadFileAsync(UserId, new MemoryStream(content), "cover.png");

        // Assert
        Assert.True(result.IsSuccess);
        Assert.Equal(content, await anonymousClient.GetByteArrayAsync(result.Value, TestContext.Current.CancellationToken));

        var listing = await anonymousClient.GetAsync(
            $"{containerClient.Uri}?restype=container&comp=list", TestContext.Current.CancellationToken);
        Assert.False(listing.IsSuccessStatusCode);
    }
}
