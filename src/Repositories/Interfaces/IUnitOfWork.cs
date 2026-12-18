using Microsoft.EntityFrameworkCore.Storage;

namespace SACA.Repositories.Interfaces
{
    public interface IUnitOfWork
    {
        void SaveChanges();
        Task SaveChangesAsync();
        Task<IDbContextTransaction> BeginTransactionAsync();
    }
}
