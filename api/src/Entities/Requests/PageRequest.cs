namespace SACA.Entities.Requests
{
    /// <summary>
    /// Paginação opcional (?page=1&amp;pageSize=20). Sem nenhum dos dois, a lista
    /// vem inteira, como antes. O total sai sempre no cabeçalho X-Total-Count.
    /// </summary>
    public record PageRequest
    {
        public const int DefaultPageSize = 20;
        public const int MaxPageSize = 100;

        public int? Page { get; init; }
        public int? PageSize { get; init; }

        public bool IsPaged => Page.HasValue || PageSize.HasValue;
        public int Skip => ((Page ?? 1) - 1) * Take;
        public int Take => PageSize ?? DefaultPageSize;
    }
}
