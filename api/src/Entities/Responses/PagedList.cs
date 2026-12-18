namespace SACA.Entities.Responses
{
    /// <summary>Uma página da lista e o total de itens, que vai no cabeçalho X-Total-Count.</summary>
    public record PagedList<T>(List<T> Items, int TotalCount)
    {
        public PagedList<TResult> Map<TResult>(Func<T, TResult> map) => new(Items.Select(map).ToList(), TotalCount);
    }
}
