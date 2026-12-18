using FluentValidation;
using SACA.Entities.Requests;

namespace SACA.Validators
{
    public class PageRequestValidator : AbstractValidator<PageRequest>
    {
        public PageRequestValidator()
        {
            RuleFor(x => x.Page)
                .GreaterThanOrEqualTo(1).WithMessage("A página começa em 1")
                .When(x => x.Page.HasValue);

            RuleFor(x => x.PageSize)
                .InclusiveBetween(1, PageRequest.MaxPageSize).WithMessage($"O tamanho da página vai de 1 a {PageRequest.MaxPageSize}")
                .When(x => x.PageSize.HasValue);
        }
    }
}
