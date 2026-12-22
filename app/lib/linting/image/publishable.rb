# frozen_string_literal: true

module Linting
  module Image
    # Publishing refuses an image that isn't a regular file inside the content
    # root (see Util::ContentPath), so linting reports it first
    module Publishable
      def publishable?(path)
        Util::ContentPath.resolve(Linting::Annotation.root_directory, path).present?
      end

      def unpublishable_message(relative_path)
        "This file (#{relative_path}) isn't a regular file inside this repo, so it can't be published. " \
          'Check that no ../ path or symlink leads out of the repo.'
      end
    end
  end
end
