import SwiftUI

private let signInIconSize: CGFloat = 56
private let signInMaxWidth: CGFloat = 420

/// The first screen of the app, until the user signs in.
struct SignInView: View {
    @Bindable var viewModel: AccountViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: spacingExtraLarge) {
                header
                fields
                buttons
                status
            }
            .frame(maxWidth: signInMaxWidth)
            .padding(.horizontal)
            .padding(.vertical, spacingHuge)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var header: some View {
        VStack(spacing: spacingSmall) {
            Image(systemName: symbolNameSignIn)
                .font(.system(size: signInIconSize))
                .foregroundStyle(.tint)
            Text("My Next Movie")
                .font(.system(.largeTitle, design: .serif, weight: .bold))
            Text("Sign in to keep your saved movies on every device.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }

    private var fields: some View {
        VStack(spacing: spacingMedium) {
            TextField("Email", text: $viewModel.email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Password", text: $viewModel.password)
                .textContentType(.password)
                .onSubmit(signIn)
        }
        .textFieldStyle(.roundedBorder)
    }

    private var buttons: some View {
        VStack(spacing: spacingMedium) {
            Button(action: signIn) {
                Text("Sign In").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!viewModel.canSignIn)
            Button(action: signUp) {
                Text("Create Account").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!viewModel.canSignUp)
        }
        .controlSize(.large)
    }

    @ViewBuilder
    private var status: some View {
        if viewModel.state == .loading {
            ProgressView()
        } else if viewModel.state == .failed {
            Text(viewModel.errorMessage)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        } else if viewModel.isWaitingForEmailConfirmation {
            Text("Check your email and tap the link to confirm the account, then sign in.")
                .multilineTextAlignment(.center)
        } else {
            Text("A new account needs a password of at least \(minimumPasswordLength) characters.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func signIn() {
        if !viewModel.canSignIn {
            return
        }
        Task { await viewModel.signIn() }
    }

    private func signUp() {
        Task { await viewModel.signUp() }
    }
}

/// A view model for previews, without Supabase: any email and password signs in.
func previewAccountViewModel(signedInEmail: String) -> AccountViewModel {
    let account = AccountService(
        signedInEmail: { signedInEmail },
        signIn: { email, _ in email },
        signUp: { email, _ in email },
        signOut: {}
    )
    return AccountViewModel(account: account, syncSavedMovies: {}, clearSavedMovies: {})
}

#Preview {
    SignInView(viewModel: previewAccountViewModel(signedInEmail: ""))
}
