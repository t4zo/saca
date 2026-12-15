using Microsoft.EntityFrameworkCore;
using SACA.Entities.Requests;
using SACA.Entities.Responses;

namespace SACA.Extensions
{
    public static class PagingExtensions
    {
        /// <summary>A consulta precisa vir ordenada, para as páginas não se sobreporem.</summary>
        public static async Task<PagedList<T>> ToPagedListAsync<T>(this IQueryable<T> query, PageRequest? page)
        {
            if (page is not { IsPaged: true })
            {
                var all = await query.ToListAsync();
                return new PagedList<T>(all, all.Count);
            }

            var totalCount = await query.CountAsync();
            var items = await query.Skip(page.Skip).Take(page.Take).ToListAsync();
            return new PagedList<T>(items, totalCount);
        }
    }
}
