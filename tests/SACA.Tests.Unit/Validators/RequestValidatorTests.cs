using FluentValidation.TestHelper;
using SACA.Entities.Requests;
using SACA.Validators;

namespace SACA.Tests.Unit.Validators;

public class RequestValidatorTests
{
    private readonly SignUpRequestValidator _signUp = new();
    private readonly SignInRequestValidator _signIn = new();

    [Fact]
    public void SignUp_ShouldAcceptValidRequest()
    {
        var request = new SignUpRequest { UserName = "maria", Email = "maria@saca.test", Password = "senha1", ConfirmPassword = "senha1" };

        _signUp.TestValidate(request).ShouldNotHaveAnyValidationErrors();
    }

    [Fact]
    public void SignUp_ShouldRejectInvalidFields()
    {
        var request = new SignUpRequest { UserName = "", Email = "não-é-email", Password = "123", ConfirmPassword = "outra" };

        var result = _signUp.TestValidate(request);

        result.ShouldHaveValidationErrorFor(x => x.UserName);
        result.ShouldHaveValidationErrorFor(x => x.Email);
        result.ShouldHaveValidationErrorFor(x => x.Password);
        result.ShouldHaveValidationErrorFor(x => x.ConfirmPassword);
    }

    [Fact]
    public void SignIn_ShouldRequireEmailAndPassword()
    {
        var result = _signIn.TestValidate(new SignInRequest());

        result.ShouldHaveValidationErrorFor(x => x.Email);
        result.ShouldHaveValidationErrorFor(x => x.Password);
    }

    [Fact]
    public void SignIn_ShouldAcceptValidRequest()
    {
        _signIn.TestValidate(new SignInRequest { Email = "maria@saca.test", Password = "senha1" }).ShouldNotHaveAnyValidationErrors();
    }
}
