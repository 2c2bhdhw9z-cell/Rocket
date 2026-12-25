import Foundation

/// What happens after GitHub hands over a token. The account is found from the token itself, so a
/// fresh sign-in never needs an account that isn't known yet, and a working token never lands back on Welcome
/// unless GitHub itself says it is no longer valid (and then it says so).
public enum SignInFinish {
    public enum Outcome: Sendable {
        /// Everything loaded.
        case ready(GitHubUser)
        /// Signed in; part of the loading failed. Go in (with cached data) and show the problem.
        case inWithProblem(GitHubUser, FriendlyError)
        /// Signed in, but the account couldn't be read (no network, GitHub down). Show the problem with Try again.
        case problem(FriendlyError)
        /// The data repository couldn't be created; show the repo help.
        case repoBlocked(GitHubAPI.RepoCreationError, GitHubUser?)
        /// Signed in, but the storage this account had isn't there. Say so; never carry on with an empty one.
        case storageMissing(RocketDataRepo.NotFound, GitHubUser)
        /// GitHub said this token isn't valid. Show why on the sign-in screen.
        case signInAgain(FriendlyError)
    }

    public static func isSignInInvalid(_ error: Error) -> Bool {
        (error as? FriendlyError)?.action == FriendlyError.signInAgainAction
    }

    public static func friendly(_ error: Error) -> FriendlyError {
        if let f = error as? FriendlyError { return f }
        if error is URLError || (error as NSError).domain == NSURLErrorDomain {
            return FriendlyError("Signed in, but Rocket can't reach GitHub right now.", detail: error.localizedDescription)
        }
        return FriendlyError("Signed in, but something went wrong loading your account.", detail: "\(error)")
    }

    /// `cachedUser` is the account from the last good launch (so an offline launch still goes in).
    @MainActor
    public static func run(cachedUser: GitHubUser?,
                           fetchUser: () async throws -> GitHubUser,
                           load: (GitHubUser) async throws -> Void) async -> Outcome {
        let user: GitHubUser
        do {
            user = try await fetchUser()
        } catch {
            if isSignInInvalid(error) { return .signInAgain(error as! FriendlyError) }
            if let r = error as? GitHubAPI.RepoCreationError { return .repoBlocked(r, cachedUser) }
            if let cachedUser { return .inWithProblem(cachedUser, friendly(error)) }
            return .problem(friendly(error))
        }
        do {
            try await load(user)
            return .ready(user)
        } catch let r as GitHubAPI.RepoCreationError {
            return .repoBlocked(r, user)
        } catch let n as RocketDataRepo.NotFound {
            return .storageMissing(n, user)
        } catch {
            if isSignInInvalid(error) { return .signInAgain(error as! FriendlyError) }
            return .inWithProblem(user, friendly(error))
        }
    }
}
