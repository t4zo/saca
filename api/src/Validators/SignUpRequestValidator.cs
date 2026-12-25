using FluentValidation;
using SACA.Entities.Requests;

namespace SACA.Validators
{
    public class SignUpRequestValidator : AbstractValidator<SignUpRequest>
    {
        public SignUpRequestValidator()
        {
            RuleFor(x => x.UserName).NotEmpty().WithMessage("Usuário não informado");

            RuleFor(x => x.Email).NotEmpty().WithMessage("Email não informado")
                .EmailAddress().WithMessage("Endereço de email inválido")
                .MaximumLength(256).WithMessage("Email com mais de 256 caracteres");

            // As regras da senha ficam no Identity, que responde com o "detail" que o app mostra
            RuleFor(x => x.Password).NotEmpty().WithMessage("Senha não informada");

            RuleFor(x => x.ConfirmPassword).Equal(x => x.Password).WithMessage("Senhas não conferem");
        }
    }
}