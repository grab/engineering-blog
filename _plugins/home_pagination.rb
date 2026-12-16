# frozen_string_literal: true

require 'jekyll-paginate'

module GrabTechBlog
  class HomePager
    attr_reader :page, :per_page, :posts, :total_posts, :total_pages,
                :previous_page, :previous_page_path, :next_page, :next_page_path

    def initialize(site, page, all_posts, total_pages, first_page_size, later_page_size)
      @page = page
      @per_page = page == 1 ? first_page_size : later_page_size
      @total_posts = all_posts.size
      @total_pages = total_pages
      offset = page == 1 ? 0 : first_page_size + (page - 2) * later_page_size
      @posts = all_posts.slice(offset, @per_page) || []
      @previous_page = page > 1 ? page - 1 : nil
      @next_page = page < total_pages ? page + 1 : nil
      @previous_page_path = Jekyll::Paginate::Pager.paginate_path(site, @previous_page)
      @next_page_path = Jekyll::Paginate::Pager.paginate_path(site, @next_page)
    end

    def to_liquid
      {
        'page' => page,
        'per_page' => per_page,
        'posts' => posts,
        'total_posts' => total_posts,
        'total_pages' => total_pages,
        'previous_page' => previous_page,
        'previous_page_path' => previous_page_path,
        'next_page' => next_page,
        'next_page_path' => next_page_path
      }
    end
  end

  class HomePagination < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      template = Jekyll::Paginate::Pagination.new.template_page(site)
      return unless template

      settings = site.config.fetch('home_pagination')
      first_page_size = settings.fetch('first_page_size').to_i
      later_page_size = settings.fetch('later_page_size').to_i
      raise ArgumentError, 'Home pagination sizes must be positive' if first_page_size <= 0 || later_page_size <= 0

      posts = site.site_payload['site']['posts'].reject { |post| post['hidden'] }
      remaining = [posts.size - first_page_size, 0].max
      total_pages = 1 + (remaining + later_page_size - 1) / later_page_size

      (1..total_pages).each do |number|
        pager = HomePager.new(site, number, posts, total_pages, first_page_size, later_page_size)
        if number == 1
          template.pager = pager
        else
          page = Jekyll::Page.new(site, site.source, template.dir, template.name)
          page.pager = pager
          page.dir = Jekyll::Paginate::Pager.paginate_path(site, number)
          site.pages << page
        end
      end
    end
  end
end
