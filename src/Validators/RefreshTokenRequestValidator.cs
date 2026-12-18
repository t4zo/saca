using FluentValidation;
using SACA.Entities.Requests;

namespace SACA.Validators
{
    public class RefreshTokenRequestValidator : AbstractValidator<RefreshTokenRequest>
    {
        public RefreshTokenRequestValidator()
        {
            RuleFor(x => x.RefreshToken).NotEmpty().WithMessage("Refresh token não informado")
                .MaximumLength(200).WithMessage("Refresh token inválido");
        }
    }
}
