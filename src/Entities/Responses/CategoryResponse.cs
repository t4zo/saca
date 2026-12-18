namespace SACA.Entities.Responses
{
    public record CategoryResponse(int Id, string Name, IReadOnlyList<ImageResponse> Images);
}
