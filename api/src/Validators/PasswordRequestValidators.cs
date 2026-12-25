using FluentValidation;
using SACA.Entities.Requests;

namespace SACA.Validators
{
    public class ChangePasswordRequestValidator : AbstractValidator<ChangePasswordRequest>
    {
        public ChangePasswordRequestValidator()
        {
            RuleFor(x => x.CurrentPassword).NotEmpty().WithMessage("Senha atual não informada");

            RuleFor(x => x.NewPassword).NotEmpty().WithMessage("Senha nova não informada")
                .MinimumLength(6).WithMessage("Senha menor que 6 caracteres")
                .NotEqual(x => x.CurrentPassword).WithMessage("A senha nova precisa ser diferente da atual");

            RuleFor(x => x.RefreshToken).MaximumLength(200).WithMessage("Refresh token inválido");
        }
    }

    public class ForgotPasswordRequestValidator : AbstractValidator<ForgotPasswordRequest>
    {
        public ForgotPasswordRequestValidator()
        {
            RuleFor(x => x.Email).NotEmpty().WithMessage("Email não informado")
                .EmailAddress().WithMessage("Endereço de email inválido");
        }
    }

    public class ResetPasswordRequestValidator : AbstractValidator<ResetPasswordRequest>
    {
        public ResetPasswordRequestValidator()
        {
            RuleFor(x => x.Email).NotEmpty().WithMessage("Email não informado")
                .EmailAddress().WithMessage("Endereço de email inválido");

            RuleFor(x => x.Code).NotEmpty().WithMessage("Código não informado")
                .MaximumLength(50).WithMessage("Código inválido");

            RuleFor(x => x.NewPassword).NotEmpty().WithMessage("Senha nova não informada")
                .MinimumLength(6).WithMessage("Senha menor que 6 caracteres");
        }
    }
}
