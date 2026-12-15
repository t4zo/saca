using Microsoft.EntityFrameworkCore.Storage;

namespace SACA.Repositories.Interfaces
{
    public interface IUnityOfWork
    {
        void SaveChanges();
        Task SaveChangesAsync();
        Task<IDbContextTransaction> BeginTransactionAsync();
    }
}
